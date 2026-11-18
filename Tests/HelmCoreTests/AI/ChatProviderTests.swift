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

    @Test func anthropicDefaultsToSonnetFiveFive() {
        #expect(AnthropicProvider.defaultModel == "claude-sonnet-5-5")
    }
}
