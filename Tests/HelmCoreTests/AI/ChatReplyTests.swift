import Foundation
import GRDB
import Testing
@testable import HelmCore

struct ChatReplyTests {
    @Test func toolRowsSplitTheReplyInShownOrder() {
        var reply = ChatReply()
        let steps = [
            ChatEvent.session(id: "s1"), .textDelta("Baxıram "), .toolUse(name: "Bash", input: "{}"),
            .textDelta("🙂 "), .textDelta("bir fayl."), .finished, .textDelta("late")
        ].flatMap { reply.apply($0) }
        #expect(steps == [
            .session("s1"), .save(.assistant, "Baxıram "), .save(.tool, "Bash\n{}"), .save(.assistant, "🙂 bir fayl."),
            .finished
        ])
        #expect(reply.draft.isEmpty)
        #expect(reply.isDone)
    }

    @Test func aFailureKeepsThePartialText() {
        var reply = ChatReply()
        #expect(!reply.hasStarted)
        #expect(reply.apply(.textDelta("Half")) == [])
        #expect(reply.hasStarted)
        #expect(reply.draft == "Half")
        #expect(reply.apply(.failed("Overloaded")) == [.save(.assistant, "Half"), .failed("Overloaded")])
    }

    @Test func aParsedFixtureSavesEachPartOfTheReplyOnce() throws {
        var parser = ClaudeCodeStreamParser()
        var reply = ChatReply()
        let events = parser.parse(aiFixture("claude-code-tool-use.jsonl")) + parser.finish()
        let saved = events.flatMap { reply.apply($0) }.compactMap { step -> String? in
            if case .save(_, let text) = step { text } else { nil }
        }
        #expect(saved == ["Baxıram ", "Bash\n{\"command\":\"ls\",\"description\":\"List files\"}", "🙂 bir fayl var."])
    }
}

@MainActor
struct AIProviderConfigTests {
    private let claude = URL(fileURLWithPath: "/usr/local/bin/claude")
    private let folder = URL(fileURLWithPath: "/tmp")

    @Test func providersRoundTripThroughSettingsWithoutKeys() throws {
        let database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
        let store = try SettingsStore(database)
        #expect(store.value(.aiProviders) == [.claudeCode])
        #expect(store.value(.aiDefaultModel) == nil)
        let anthropic = AIProviderConfig.new(.anthropic)
        let choice = AIModelChoice(providerID: anthropic.id, model: "claude-sonnet-5-5")
        try store.set([.claudeCode, anthropic], for: .aiProviders)
        try store.set(choice, for: .aiDefaultModel)

        let reopened = try SettingsStore(database)
        #expect(reopened.value(.aiProviders) == [.claudeCode, anthropic])
        #expect(reopened.value(.aiDefaultModel) == choice)
        let stored = try database.read { db in try String.fetchAll(db, sql: "SELECT value FROM settings") }
        #expect(!stored.contains { $0.lowercased().contains("key") })
    }

    @Test func modelChoiceKeepsSlashesInTheModelName() {
        let choice = AIModelChoice(raw: "01ABC/openai/gpt-5")
        #expect(choice?.providerID == "01ABC")
        #expect(choice?.model == "openai/gpt-5")
        #expect(choice?.raw == "01ABC/openai/gpt-5")
        #expect(AIModelChoice(raw: "noslash") == nil)
    }

    @Test func aMissingSavedChoiceFallsToTheFirstModel() {
        let router = AIProviderConfig(
            id: "r", kind: .openAICompatible, name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1",
            models: ["a", "b"]
        )
        let providers = [AIProviderConfig.claudeCode, router]
        #expect(AIModelChoice.all(providers).map(\.raw) == ["claude-code/default", "r/a", "r/b"])
        #expect(AIModelChoice.current(saved: AIModelChoice(raw: "r/b"), in: providers)?.raw == "r/b")
        #expect(AIModelChoice.current(saved: AIModelChoice(raw: "gone/x"), in: providers)?.raw == "claude-code/default")
    }

    @Test func claudeCodeDefaultModelPassesNoModelFlag() throws {
        let provider = try AIProviderConfig.claudeCode.provider(
            model: "default", apiKey: nil, baseURLOverride: nil, claudeExecutable: claude, folder: folder
        )
        guard case let .process(executable, arguments, directory, _) = provider.invocation(
            history: [ChatTurn(role: .user, text: "hi")], sessionID: nil, instructions: ""
        ) else {
            Issue.record("Claude Code must run a process")
            return
        }
        #expect(executable == claude)
        #expect(directory == folder)
        #expect(!arguments.contains("--model"))
        let opus = try AIProviderConfig.claudeCode.provider(
            model: "opus", apiKey: nil, baseURLOverride: nil, claudeExecutable: claude, folder: folder
        )
        guard case let .process(_, opusArguments, _, _) = opus.invocation(
            history: [], sessionID: nil, instructions: ""
        ) else {
            Issue.record("Claude Code must run a process")
            return
        }
        #expect(opusArguments.split(separator: "--model").last?.first == "opus")
    }

    @Test func theBaseURLOverrideReachesEveryHTTPProvider() throws {
        let stub = URL(string: "http://127.0.0.1:8765")
        for config in [AIProviderConfig.new(.anthropic), .new(.openAICompatible)] {
            let provider = try config.provider(
                model: "m", apiKey: "k", baseURLOverride: stub, claudeExecutable: claude, folder: folder
            )
            guard case let .http(request) = provider.invocation(history: [], sessionID: nil, instructions: "") else {
                Issue.record("\(config.kind) must send an HTTP request")
                continue
            }
            #expect(request.url?.host() == "127.0.0.1")
            #expect(request.url?.port == 8765)
        }
    }

    @Test func anthropicWithoutAKeyIsASetupError() {
        #expect(throws: AIProviderConfig.SetupError(message: "Add an API Key for Anthropic in Settings")) {
            try AIProviderConfig.new(.anthropic).provider(
                model: "m", apiKey: "", baseURLOverride: nil, claudeExecutable: claude, folder: folder
            )
        }
        let local = AIProviderConfig(
            id: "o", kind: .openAICompatible, name: "Ollama", baseURL: "http://localhost:11434/v1", models: ["llama"]
        )
        #expect(throws: Never.self) {
            try local.provider(
                model: "llama", apiKey: nil, baseURLOverride: nil, claudeExecutable: claude, folder: folder
            )
        }
    }

    @Test(arguments: ["http://api.example.com/v1", "ftp://localhost/v1", "file:///tmp/v1", "https:///v1"])
    func anUnsafeBaseURLIsASetupError(baseURL: String) {
        let config = AIProviderConfig(id: "o", kind: .openAICompatible, name: "Open", baseURL: baseURL, models: ["m"])
        #expect(throws: AIProviderConfig.SetupError(message: "Open Has No Valid Base URL")) {
            try config.provider(model: "m", apiKey: "k", baseURLOverride: nil, claudeExecutable: claude, folder: folder)
        }
    }
}

struct ChatMarkdownTests {
    @Test func fencedCodeSplitsFromProse() {
        let text = "Run this:\n```swift\nlet a = 1\n\nprint(a)\n```\nDone."
        #expect(ChatMarkdown.blocks(text) == [.prose("Run this:"), .code("let a = 1\n\nprint(a)"), .prose("Done.")])
    }

    @Test func anOpenFenceWhileStreamingRunsToTheEnd() {
        #expect(ChatMarkdown.blocks("Hi\n```\nlet a") == [.prose("Hi"), .code("let a")])
    }

    @Test func aBlankLineEndsAProseBlockAndStaysInIt() {
        #expect(ChatMarkdown.blocks("One\nline.\n\nTwo") == [.prose("One\nline.\n"), .prose("Two")])
    }

    @Test func parsingOnlyFromOpenStartWhileStreamingGivesTheBlocksOfTheWholeText() {
        let text = "Intro **bold**\nsame paragraph\n\n\nNext.\n```swift\nlet a = 1\n\nb\n```\n\nAfter `code`.\n\nEnd"
        var closed: [ChatMarkdown.Block] = []
        var start = text.startIndex
        for end in text.indices.dropFirst() + [text.endIndex] {
            let split = ChatMarkdown.split(text[start..<end])
            closed += split.closed
            start = split.openStart
            #expect(closed + (split.open.map { [$0] } ?? []) == ChatMarkdown.blocks(String(text[..<end])))
        }
    }
}
