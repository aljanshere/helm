import Testing
import HelmCore

struct SnippetTests {
    @Test func storesTheNineLanguagesOfTheSnippetsLanguageCheck() {
        let stored = SnippetLanguage.allCases.map(\.rawValue)
        #expect(stored == ["plain", "json", "shell", "swift", "javascript", "typescript", "python", "sql", "html"])
    }

    @Test func defaultsToPlainText() {
        #expect(Snippet(id: "1", name: "Sig", text: "Best, Aljan").language == .plain)
    }
}
