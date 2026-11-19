import Foundation

public enum ChatRole: String, Encodable, Sendable {
    case user, assistant, system
}

public struct ChatTurn: Equatable, Encodable, Sendable {
    public let role: ChatRole
    public let text: String

    public init(role: ChatRole, text: String) {
        self.role = role
        self.text = text
    }

    enum CodingKeys: String, CodingKey {
        case role
        case text = "content"
    }
}

/// What the app runs to get one streamed reply. The bytes it reads go to `ChatProvider.makeParser()`.
public enum ChatInvocation: Sendable {
    case http(URLRequest)
    case process(executable: URL, arguments: [String], workingDirectory: URL, input: Data)
}

public protocol ChatProvider: Sendable {
    var name: String { get }
    /// `sessionID` is the id a previous reply reported through `ChatEvent.session`, if any.
    func invocation(history: [ChatTurn], sessionID: String?, instructions: String) -> ChatInvocation
    func makeParser() -> any StreamParser
}

private struct StreamingBody: Encodable {
    let model: String
    let maxTokens: Int?
    let stream = true
    /// Anthropic takes the system prompt here; OpenAI-compatible servers take it as the first message.
    var system: String?
    let messages: [ChatTurn]

    enum CodingKeys: String, CodingKey {
        case model, stream, system, messages
        case maxTokens = "max_tokens"
    }
}

private func postRequest(_ url: URL, body: StreamingBody) -> URLRequest {
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "content-type")
    request.setValue("text/event-stream", forHTTPHeaderField: "accept")
    // Encoding a struct of strings and ints cannot fail.
    request.httpBody = try? JSONEncoder().encode(body)
    return request
}

public struct AnthropicProvider: ChatProvider, CustomStringConvertible, CustomReflectable {
    public static let defaultModel = "claude-sonnet-5-5"
    public static let defaultBaseURL = URL(string: "https://api.anthropic.com")!

    public let name = "Anthropic"
    public let model: String
    public let baseURL: URL
    private let apiKey: String

    public init(apiKey: String, model: String = Self.defaultModel, baseURL: URL = Self.defaultBaseURL) {
        self.apiKey = apiKey
        self.model = model
        self.baseURL = baseURL
    }

    /// Written by hand so a log, `print`, or `dump` never shows `apiKey`.
    public var description: String { "\(name)(model: \(model), baseURL: \(baseURL))" }
    public var customMirror: Mirror { Mirror(self, children: ["name": name, "model": model, "baseURL": baseURL]) }

    public func invocation(history: [ChatTurn], sessionID: String?, instructions: String) -> ChatInvocation {
        let body = StreamingBody(
            model: model, maxTokens: 8192, system: instructions.isEmpty ? nil : instructions, messages: history
        )
        var request = postRequest(baseURL.appending(path: "v1/messages"), body: body)
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        return .http(request)
    }

    public func makeParser() -> any StreamParser { AnthropicStreamParser() }
}

/// One kind for OpenAI, OpenRouter, Ollama, and LM Studio. Local servers take no key.
public struct OpenAICompatibleProvider: ChatProvider, CustomStringConvertible, CustomReflectable {
    public let name: String
    public let model: String
    public let baseURL: URL
    private let apiKey: String?

    public init(name: String, baseURL: URL, model: String, apiKey: String?) {
        self.name = name
        self.baseURL = baseURL
        self.model = model
        self.apiKey = apiKey
    }

    /// Written by hand so a log, `print`, or `dump` never shows `apiKey`.
    public var description: String { "\(name)(model: \(model), baseURL: \(baseURL))" }
    public var customMirror: Mirror { Mirror(self, children: ["name": name, "model": model, "baseURL": baseURL]) }

    public func invocation(history: [ChatTurn], sessionID: String?, instructions: String) -> ChatInvocation {
        let system = instructions.isEmpty ? [] : [ChatTurn(role: .system, text: instructions)]
        let body = StreamingBody(model: model, maxTokens: nil, messages: system + history)
        var request = postRequest(baseURL.appending(path: "chat/completions"), body: body)
        if let apiKey { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "authorization") }
        return .http(request)
    }

    public func makeParser() -> any StreamParser { OpenAIStreamParser() }
}

/// Runs the local `claude` CLI, which keeps the conversation itself, so only the newest user turn is sent.
public struct ClaudeCodeProvider: ChatProvider {
    public let name = "Claude Code"
    public let executable: URL
    public let workingDirectory: URL
    /// nil uses the model from the user's Claude Code settings.
    public let model: String?

    public init(executable: URL, workingDirectory: URL, model: String? = nil) {
        self.executable = executable
        self.workingDirectory = workingDirectory
        self.model = model
    }

    public func invocation(history: [ChatTurn], sessionID: String?, instructions: String) -> ChatInvocation {
        // stream-json in print mode requires --verbose; partial messages give token-level text deltas.
        var arguments = ["-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages"]
        if let model { arguments += ["--model", model] }
        if let sessionID { arguments += ["--resume", sessionID] }
        if !instructions.isEmpty { arguments += ["--append-system-prompt", instructions] }
        // The prompt goes through stdin so a message starting with "-" is never read as a flag.
        let prompt = history.last { $0.role == .user }?.text ?? ""
        return .process(
            executable: executable, arguments: arguments, workingDirectory: workingDirectory, input: Data(prompt.utf8)
        )
    }

    public func makeParser() -> any StreamParser { ClaudeCodeStreamParser() }
}
