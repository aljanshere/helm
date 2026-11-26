import Foundation

/// One configured provider, as stored in the `ai_providers` setting. Its API key lives only in the Keychain.
public struct AIProviderConfig: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case claudeCode, anthropic, openAICompatible
    }

    /// The Claude Code model that passes no `--model`, so the CLI uses the user's own setting.
    public static let claudeCodeDefaultModel = "default"

    public static let claudeCode = AIProviderConfig(
        id: "claude-code", kind: .claudeCode, name: "Claude Code", baseURL: "", models: [claudeCodeDefaultModel]
    )

    public let id: String
    public var kind: Kind
    public var name: String
    public var baseURL: String
    public var models: [String]

    public init(id: String, kind: Kind, name: String, baseURL: String, models: [String]) {
        self.id = id
        self.kind = kind
        self.name = name
        self.baseURL = baseURL
        self.models = models
    }

    public static func new(_ kind: Kind, at now: Date = Date()) -> AIProviderConfig {
        switch kind {
        case .claudeCode: claudeCode
        case .anthropic:
            AIProviderConfig(
                id: ulid(at: now), kind: kind, name: "Anthropic",
                baseURL: AnthropicProvider.defaultBaseURL.absoluteString, models: [AnthropicProvider.defaultModel]
            )
        case .openAICompatible:
            AIProviderConfig(
                id: ulid(at: now), kind: kind, name: "OpenAI", baseURL: "https://api.openai.com/v1", models: []
            )
        }
    }

    public struct SetupError: Error, Equatable {
        public let message: String

        public init(message: String) {
            self.message = message
        }
    }

    /// `baseURLOverride` is `HELM_AI_BASE_URL`, which points every HTTP provider at the verify stub.
    public func provider(
        model: String, apiKey: String?, baseURLOverride: URL?, claudeExecutable: URL, folder: URL
    ) throws(SetupError) -> any ChatProvider {
        if kind == .claudeCode {
            return ClaudeCodeProvider(
                executable: claudeExecutable, workingDirectory: folder,
                model: model == Self.claudeCodeDefaultModel ? nil : model
            )
        }
        guard let url = baseURLOverride ?? URL(string: baseURL), Self.isSafe(url) else {
            throw SetupError(message: "\(name) Has No Valid Base URL")
        }
        let key = apiKey.flatMap { $0.isEmpty ? nil : $0 }
        guard kind == .anthropic else {
            return OpenAICompatibleProvider(name: name, baseURL: url, model: model, apiKey: key)
        }
        guard let key else { throw SetupError(message: "Add an API Key for \(name) in Settings") }
        return AnthropicProvider(apiKey: key, model: model, baseURL: url)
    }

    /// The key travels in a header, so plain http is allowed only to this Mac.
    static func isSafe(_ url: URL) -> Bool {
        switch url.scheme?.lowercased() {
        case "https": url.host() != nil
        case "http": ["localhost", "127.0.0.1", "::1"].contains(url.host()?.lowercased())
        default: false
        }
    }
}

/// A model of one provider, stored as `<provider id>/<model>`. A model name may hold `/` itself, as OpenRouter's do.
public struct AIModelChoice: Hashable, Sendable {
    public let providerID: String
    public let model: String

    public init(providerID: String, model: String) {
        self.providerID = providerID
        self.model = model
    }

    public init?(raw: String) {
        guard let slash = raw.firstIndex(of: "/") else { return nil }
        providerID = String(raw[..<slash])
        model = String(raw[raw.index(after: slash)...])
    }

    public var raw: String { "\(providerID)/\(model)" }

    /// Every model of every provider, in Settings order.
    public static func all(_ providers: [AIProviderConfig]) -> [AIModelChoice] {
        providers.flatMap { provider in provider.models.map { AIModelChoice(providerID: provider.id, model: $0) } }
    }

    /// The saved choice while it still exists, else the first model of the first provider.
    public static func current(saved: AIModelChoice?, in providers: [AIProviderConfig]) -> AIModelChoice? {
        let choices = all(providers)
        return saved.flatMap { choices.contains($0) ? $0 : nil } ?? choices.first
    }

    /// The Translate card's models: an HTTP provider's only, because a Claude Code session per keystroke pause would
    /// be far too slow.
    public static func translationProviders(_ providers: [AIProviderConfig]) -> [AIProviderConfig] {
        providers.filter { $0.kind != .claudeCode }
    }
}

extension SettingKey where Value == [AIProviderConfig] {
    public static var aiProviders: Self {
        Self(
            name: "ai_providers",
            defaultValue: [.claudeCode],
            parse: { try? JSONDecoder().decode([AIProviderConfig].self, from: Data($0.utf8)) },
            // Encoding plain strings cannot fail, and JSON is UTF-8.
            format: { (try? JSONEncoder().encode($0)).flatMap { String(bytes: $0, encoding: .utf8) } ?? "[]" }
        )
    }
}

extension SettingKey where Value == AIModelChoice? {
    public static var aiDefaultModel: Self {
        Self(
            name: "ai_default_model", defaultValue: nil, parse: { .some(AIModelChoice(raw: $0)) },
            format: { $0?.raw ?? "" }
        )
    }

    /// The model that translates the pairs Apple Translation cannot, apart from the chat's model.
    public static var translateModel: Self {
        Self(
            name: "translate_model", defaultValue: nil, parse: { .some(AIModelChoice(raw: $0)) },
            format: { $0?.raw ?? "" }
        )
    }
}

/// Which side panes of the AI Chat window show. A new data folder hides both.
public struct AIChatLayout: Codable, Equatable, Sendable {
    public var showsSidebar: Bool
    public var showsChatSettings: Bool

    public init(showsSidebar: Bool = false, showsChatSettings: Bool = false) {
        self.showsSidebar = showsSidebar
        self.showsChatSettings = showsChatSettings
    }
}

extension SettingKey where Value == AIChatLayout {
    public static var aiChatLayout: Self {
        Self(
            name: "ai_chat_layout",
            defaultValue: AIChatLayout(),
            parse: { try? JSONDecoder().decode(AIChatLayout.self, from: Data($0.utf8)) },
            // Encoding two booleans cannot fail, and JSON is UTF-8.
            format: { (try? JSONEncoder().encode($0)).flatMap { String(bytes: $0, encoding: .utf8) } ?? "{}" }
        )
    }
}
