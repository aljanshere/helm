import Foundation
import HelmCore
import Testing

struct ChatProviderTests {
    static let key = "sk-secret-0123456789"

    static let providers: [any ChatProvider] = [
        AnthropicProvider(apiKey: key),
        OpenAICompatibleProvider(name: "OpenRouter", baseURL: URL(string: "https://openrouter.ai/api/v1")!,
                                 model: "gpt-5", apiKey: key)
    ]

    @Test(arguments: providers.indices) func printingNeverShowsTheKey(index: Int) {
        let provider = Self.providers[index]
        var dumped = ""
        dump(provider, to: &dumped)
        for text in [String(describing: provider), String(reflecting: provider), "\(provider)", dumped] {
            #expect(!text.contains(Self.key))
            #expect(text.contains(provider.name))
        }
        let reflected = Mirror(reflecting: provider).children.map { String(describing: $0.value) }
        #expect(!reflected.isEmpty)
        #expect(!reflected.contains { $0.contains(Self.key) })
    }

    @Test func instructionsReachEveryProviderAsItsSystemPrompt() throws {
        let rule = "Answer in Azerbaijani."
        let history = [ChatTurn(role: .user, text: "salam")]
        guard case let .http(anthropic) = Self.providers[0].invocation(
            history: history, sessionID: nil, instructions: rule
        ), case let .http(openAI) = Self.providers[1].invocation(history: history, sessionID: nil, instructions: rule)
        else {
            Issue.record("HTTP providers must send a request")
            return
        }
        let anthropicBody = try #require(
            JSONSerialization.jsonObject(with: anthropic.httpBody ?? Data()) as? [String: Any]
        )
        #expect(anthropicBody["system"] as? String == rule)
        let openAIBody = try #require(JSONSerialization.jsonObject(with: openAI.httpBody ?? Data()) as? [String: Any])
        let messages = try #require(openAIBody["messages"] as? [[String: String]])
        #expect(messages.first == ["role": "system", "content": rule])
        #expect(messages.count == 2)

        let claude = ClaudeCodeProvider(executable: URL(fileURLWithPath: "/bin/claude"), workingDirectory: URL(
            fileURLWithPath: "/tmp"
        ))
        guard case let .process(_, arguments, _, _) = claude.invocation(
            history: history, sessionID: nil, instructions: rule
        ) else {
            Issue.record("Claude Code must run a process")
            return
        }
        #expect(arguments.split(separator: "--append-system-prompt").last?.first == rule)
    }

    @Test func noInstructionsSendNoSystemPrompt() throws {
        let history = [ChatTurn(role: .user, text: "salam")]
        guard case let .http(anthropic) = Self.providers[0].invocation(
            history: history, sessionID: nil, instructions: ""
        ) else {
            Issue.record("Anthropic must send a request")
            return
        }
        let body = try #require(JSONSerialization.jsonObject(with: anthropic.httpBody ?? Data()) as? [String: Any])
        #expect(body["system"] == nil)
    }

    @Test func anthropicDefaultsToSonnetFiveFive() {
        #expect(AnthropicProvider.defaultModel == "claude-sonnet-5-5")
    }
}
