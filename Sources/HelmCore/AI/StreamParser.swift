import ErrorReports
import Foundation
import os

public enum ChatEvent: Equatable, Sendable {
    case session(id: String)
    /// A thinking block started (empty text) or grew. A model that omits its thinking sends only the empty start.
    case thinkingDelta(String)
    case textDelta(String)
    case toolUse(name: String, input: String)
    case finished
    case failed(ReplyFailure)
}

/// Why a reply failed: `message` for the user, and the rest for the error report, which never holds `message`.
public struct ReplyFailure: Equatable, Sendable {
    public enum Cause: String, CaseIterable, Sendable {
        case providerError = "provider_error"
        case malformedLine = "malformed_line"
        case processExit = "process_exit"
        case connectionLost = "connection_lost"
        case promptNotSent = "prompt_not_sent"
        case endedEarly = "ended_early"
        case stopped
    }

    public let cause: Cause
    /// May hold the provider's or the CLI's words, which can quote the prompt.
    public let message: String
    /// An identifier naming the failure: the provider's error type, the CLI's result subtype, the parser, or a
    /// system error domain.
    public let code: String?
    /// The provider's HTTP status, the exit status, or the system error code.
    public let number: Int?

    public init(_ cause: Cause, _ message: String, code: String? = nil, number: Int? = nil) {
        self.cause = cause
        self.message = message
        self.code = code
        self.number = number
    }

    public init(_ cause: Cause, _ message: String, error: any Error) {
        let error = error as NSError
        self.init(cause, message, code: error.domain, number: error.code)
    }

    /// The codes Helm knows, so a report never holds a string the provider or the CLI chose.
    public enum Code: String, CaseIterable, Sendable {
        case invalidRequest = "invalid_request_error", authentication = "authentication_error"
        case permission = "permission_error", notFound = "not_found_error", requestTooLarge = "request_too_large"
        case rateLimit = "rate_limit_error", api = "api_error", overloaded = "overloaded_error"
        case billing = "billing_error", timeout = "timeout_error"
        case invalidAPIKey = "invalid_api_key", modelNotFound = "model_not_found"
        case insufficientQuota = "insufficient_quota", rateLimitExceeded = "rate_limit_exceeded"
        case contextLengthExceeded = "context_length_exceeded", server = "server_error"
        case success, errorMaxTurns = "error_max_turns", errorDuringExecution = "error_during_execution"
        case errorMaxBudget = "error_max_budget_usd"
        case anthropic, openAI = "openai", claudeCode = "claude-code"
        case urlDomain = "NSURLErrorDomain", posixDomain = "NSPOSIXErrorDomain", cocoaDomain = "NSCocoaErrorDomain"
        case other
    }

    public var reportedCode: Code? {
        code.map { Code(rawValue: $0) ?? .other }
    }
}

enum ParserName: String, CaseIterable {
    case anthropic, openAI = "openai", claudeCode = "claude-code"
}

public protocol StreamParser: Sendable {
    /// Feed raw bytes as they arrive. A chunk may end mid-line or mid-character.
    mutating func parse(_ chunk: Data) -> [ChatEvent]
    /// Call once at the end of the stream, so a last line with no trailing newline is parsed too.
    mutating func finish() -> [ChatEvent]
}

/// Splits bytes on `\n` and never decodes a partial line, so a UTF-8 character split across chunks stays whole.
struct LineBuffer: Sendable {
    private var pending = Data()

    mutating func lines(_ chunk: Data) -> [Data] {
        pending.append(chunk)
        var lines: [Data] = []
        while let newline = pending.firstIndex(of: UInt8(ascii: "\n")) {
            lines.append(Self.trimmed(pending[pending.startIndex..<newline]))
            pending = Data(pending[pending.index(after: newline)...])
        }
        return lines
    }

    mutating func flush() -> [Data] {
        defer { pending = Data() }
        return pending.isEmpty ? [] : [Self.trimmed(pending[...])]
    }

    private static func trimmed(_ line: Data.SubSequence) -> Data {
        Data(line.last == UInt8(ascii: "\r") ? line.dropLast() : line)
    }
}

private let dataPrefix = Data("data:".utf8)
private let doneMarker = Data("[DONE]".utf8)

/// Server-sent events carry one JSON payload per `data:` line for both Anthropic and OpenAI.
/// shortcut: a payload spread over several `data:` lines is not joined, add it if a provider sends one.
private func ssePayloads(_ lines: [Data]) -> [Data] {
    lines.compactMap { line in
        guard line.starts(with: dataPrefix) else { return nil }
        let payload = line.dropFirst(dataPrefix.count).drop { $0 == UInt8(ascii: " ") }
        return Data(payload)
    }
}

private let log = Logger(subsystem: "com.aljan.helm", category: "ai")

private func decode<T: Decodable>(_ type: T.Type, _ payload: Data, parser: ParserName) -> T? {
    do {
        return try JSONDecoder().decode(type, from: payload)
    } catch {
        log.reportError("ai.stream.malformed parser=\(code: parser) \(error, privacy: .public)",
                        tags: lineShape(payload))
        return nil
    }
}

/// The stream line types and subtypes Helm knows, so a report never holds a string the provider chose.
enum LineType: String, CaseIterable {
    case system, assistant, user, result, streamEvent = "stream_event", rateLimitEvent = "rate_limit_event"
    case messageStart = "message_start", messageDelta = "message_delta", messageStop = "message_stop"
    case contentBlockStart = "content_block_start", contentBlockDelta = "content_block_delta"
    case contentBlockStop = "content_block_stop", ping, error
    case initialize = "init", status, success, compactBoundary = "compact_boundary"
    case errorMaxTurns = "error_max_turns", errorDuringExecution = "error_during_execution"
    case notAJSONObject = "not_a_json_object", other
}

/// The line's `type` and `subtype` for an error report, never its values, which hold the chat.
func lineShape(_ payload: Data) -> [ErrorReport.Tag] {
    guard let object = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] else {
        return [ErrorReport.Tag("line_type", LineType.notAJSONObject)]
    }
    let fields: [(StaticString, Any?)] = [
        ("line_type", object["type"]), ("line_subtype", object["subtype"]),
        ("line_event_type", (object["event"] as? [String: Any])?["type"])
    ]
    return fields.compactMap { name, value in
        (value as? String).map { ErrorReport.Tag(name, LineType(rawValue: $0) ?? .other) }
    }
}

private func malformed(_ parser: ParserName) -> ChatEvent {
    .failed(ReplyFailure(.malformedLine, "The provider sent a malformed stream line.", code: parser.rawValue))
}

/// Anthropic sends `type`; OpenAI sends a string `code`, and OpenRouter the HTTP status as a number `code`.
private struct ErrorBody: Decodable {
    let message: String
    let type: String?
    let status: Int?

    enum CodingKeys: String, CodingKey {
        case message, type, code
    }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        message = try fields.decode(String.self, forKey: .message)
        type = (try? fields.decode(String.self, forKey: .type)) ?? (try? fields.decode(String.self, forKey: .code))
        status = try? fields.decode(Int.self, forKey: .code)
    }

    var failure: ReplyFailure {
        ReplyFailure(.providerError, message, code: type, number: status)
    }
}

private struct AnthropicDelta: Decodable {
    let type: String?
    let text: String?
    let thinking: String?
}

private struct AnthropicBlock: Decodable {
    let type: String
}

private struct AnthropicEvent: Decodable {
    let type: String
    let delta: AnthropicDelta?
    let contentBlock: AnthropicBlock?
    let error: ErrorBody?

    enum CodingKeys: String, CodingKey {
        case type, delta, error
        case contentBlock = "content_block"
    }

    /// Maps one raw Messages API event. `includeStop` is false for Claude Code, whose turn ends at `result`.
    func events(includeStop: Bool) -> [ChatEvent] {
        switch type {
        case "content_block_start" where contentBlock?.type == "thinking":
            return [.thinkingDelta("")]
        case "content_block_delta" where delta?.type == "thinking_delta":
            return [.thinkingDelta(delta?.thinking ?? "")]
        case "content_block_delta" where delta?.type == "text_delta":
            return [.textDelta(delta?.text ?? "")]
        case "message_stop" where includeStop:
            return [.finished]
        case "error":
            return [.failed(error?.failure ?? ReplyFailure(.providerError, "Unknown error"))]
        default:
            return []
        }
    }
}

public struct AnthropicStreamParser: StreamParser {
    private var buffer = LineBuffer()

    public init() {}

    public mutating func parse(_ chunk: Data) -> [ChatEvent] {
        Self.events(buffer.lines(chunk))
    }

    public mutating func finish() -> [ChatEvent] {
        Self.events(buffer.flush())
    }

    private static func events(_ lines: [Data]) -> [ChatEvent] {
        ssePayloads(lines).flatMap { payload -> [ChatEvent] in
            guard let event = decode(AnthropicEvent.self, payload, parser: .anthropic) else {
                return [malformed(.anthropic)]
            }
            return event.events(includeStop: true)
        }
    }
}

private struct OpenAIDelta: Decodable {
    let content: String?
}

private struct OpenAIChoice: Decodable {
    let delta: OpenAIDelta?
}

private struct OpenAIChunk: Decodable {
    let choices: [OpenAIChoice]?
    let error: ErrorBody?
}

public struct OpenAIStreamParser: StreamParser {
    private var buffer = LineBuffer()

    public init() {}

    public mutating func parse(_ chunk: Data) -> [ChatEvent] {
        Self.events(buffer.lines(chunk))
    }

    public mutating func finish() -> [ChatEvent] {
        Self.events(buffer.flush())
    }

    private static func events(_ lines: [Data]) -> [ChatEvent] {
        ssePayloads(lines).compactMap { payload -> ChatEvent? in
            if payload == doneMarker { return .finished }
            guard let chunk = decode(OpenAIChunk.self, payload, parser: .openAI) else { return malformed(.openAI) }
            if let error = chunk.error { return .failed(error.failure) }
            guard let text = chunk.choices?.first?.delta?.content, !text.isEmpty else { return nil }
            return .textDelta(text)
        }
    }
}

private struct ClaudeCodeLine: Decodable {
    let type: String
    let subtype: String?
    let sessionID: String?
    let parentToolUseID: String?
    let isError: Bool?
    let result: String?

    enum CodingKeys: String, CodingKey {
        case type, subtype, result
        case sessionID = "session_id"
        case parentToolUseID = "parent_tool_use_id"
        case isError = "is_error"
    }
}

/// Other line types use `event` for other shapes, such as the text `"ui.render"` on a system line.
private struct ClaudeCodeStreamEvent: Decodable {
    let event: AnthropicEvent
}

/// Parses `claude -p --output-format stream-json --verbose --include-partial-messages`, one JSON object per line.
public struct ClaudeCodeStreamParser: StreamParser {
    private var buffer = LineBuffer()

    public init() {}

    public mutating func parse(_ chunk: Data) -> [ChatEvent] {
        Self.events(buffer.lines(chunk))
    }

    public mutating func finish() -> [ChatEvent] {
        Self.events(buffer.flush())
    }

    /// The CLI reports most failures only on stderr and through its exit status.
    public static func exited(status: Int32, stderr: String) -> ChatEvent? {
        guard status != 0 else { return nil }
        let last = stderr.split(whereSeparator: \.isNewline).last.map(String.init)
        return .failed(ReplyFailure(
            .processExit, last ?? "claude exited with status \(status)", number: Int(status)
        ))
    }

    private static func events(_ lines: [Data]) -> [ChatEvent] {
        lines.filter { !$0.isEmpty }.flatMap { raw -> [ChatEvent] in
            guard let line = decode(ClaudeCodeLine.self, raw, parser: .claudeCode) else {
                return [malformed(.claudeCode)]
            }
            return events(line, raw: raw)
        }
    }

    private static func events(_ line: ClaudeCodeLine, raw: Data) -> [ChatEvent] {
        // A subagent's own messages carry the id of the tool call that started it; only its result reaches the user.
        guard line.parentToolUseID == nil else { return [] }
        switch line.type {
        case "system" where line.subtype == "init":
            return line.sessionID.map { [.session(id: $0)] } ?? []
        case "stream_event":
            guard let stream = decode(ClaudeCodeStreamEvent.self, raw, parser: .claudeCode) else {
                return [malformed(.claudeCode)]
            }
            return stream.event.events(includeStop: false)
        case "assistant":
            // Text already arrived through stream_event deltas, so only tool calls are taken here.
            return toolUses(raw)
        case "result":
            guard line.isError == true else { return [.finished] }
            let message = line.result ?? line.subtype ?? "Claude Code failed"
            return [.failed(ReplyFailure(.providerError, message, code: line.subtype))]
        default:
            return []
        }
    }

    /// A tool's input has no fixed shape, so it is kept as compact JSON text for the collapsed row.
    private static func toolUses(_ raw: Data) -> [ChatEvent] {
        let object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any]
        let content = (object?["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? []
        return content.compactMap { block in
            guard block["type"] as? String == "tool_use", let name = block["name"] as? String else { return nil }
            let input = block["input"].flatMap { try? JSONSerialization.data(withJSONObject: $0, options: .sortedKeys) }
            return .toolUse(name: name, input: input.flatMap { String(bytes: $0, encoding: .utf8) } ?? "{}")
        }
    }
}
