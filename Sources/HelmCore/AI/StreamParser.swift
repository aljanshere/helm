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
    case failed(String)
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

private func decode<T: Decodable>(_ type: T.Type, _ payload: Data, parser: String) -> T? {
    do {
        return try JSONDecoder().decode(type, from: payload)
    } catch {
        log.reportError("ai.stream.malformed parser=\(parser, privacy: .reported) \(error, privacy: .public)",
                        context: lineShape(payload))
        return nil
    }
}

/// The line's `type`, `subtype`, and field names for an error report, never its values, which hold the chat.
func lineShape(_ payload: Data) -> [String: String] {
    guard let object = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any] else {
        return ["line_shape": "not_a_json_object"]
    }
    var shape = ["line_fields": object.keys.sorted().joined(separator: ",")]
    shape["line_type"] = object["type"] as? String
    shape["line_subtype"] = object["subtype"] as? String
    shape["line_event_type"] = (object["event"] as? [String: Any])?["type"] as? String
    return shape
}

private let malformed = ChatEvent.failed("The provider sent a malformed stream line.")

private struct ErrorBody: Decodable {
    let message: String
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
            return [.failed(error?.message ?? "Unknown error")]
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
            guard let event = decode(AnthropicEvent.self, payload, parser: "anthropic") else { return [malformed] }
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
            guard let chunk = decode(OpenAIChunk.self, payload, parser: "openai") else { return malformed }
            if let error = chunk.error { return .failed(error.message) }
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
    let event: AnthropicEvent?
    let isError: Bool?
    let result: String?

    enum CodingKeys: String, CodingKey {
        case type, subtype, event, result
        case sessionID = "session_id"
        case parentToolUseID = "parent_tool_use_id"
        case isError = "is_error"
    }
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
        return .failed(last ?? "claude exited with status \(status)")
    }

    private static func events(_ lines: [Data]) -> [ChatEvent] {
        lines.filter { !$0.isEmpty }.flatMap { raw -> [ChatEvent] in
            guard let line = decode(ClaudeCodeLine.self, raw, parser: "claude-code") else { return [malformed] }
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
            return line.event?.events(includeStop: false) ?? []
        case "assistant":
            // Text already arrived through stream_event deltas, so only tool calls are taken here.
            return toolUses(raw)
        case "result":
            guard line.isError == true else { return [.finished] }
            return [.failed(line.result ?? line.subtype ?? "Claude Code failed")]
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
