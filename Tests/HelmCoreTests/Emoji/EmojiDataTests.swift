import Foundation
import HelmCore
import Testing

struct EmojiDataTests {
    static let records: [EmojiRecord] = {
        let url = URL(fileURLWithPath: "../../../App/Resources/emoji.json", relativeTo: URL(fileURLWithPath: #filePath))
        do {
            return try JSONDecoder().decode([EmojiRecord].self, from: Data(contentsOf: url))
        } catch {
            Issue.record("cannot read \(url.path): \(error)")
            return []
        }
    }()

    private let index = EmojiIndex(records: Self.records)

    private func results(_ query: String) -> [String] {
        index.sections(for: query, frecency: []).first?.records.map(\.value) ?? []
    }

    @Test func holdsAtLeast3700Entries() {
        #expect(Self.records.count >= 3_700)
    }

    @Test func valuesAreUnique() {
        #expect(Set(Self.records.map(\.value)).count == Self.records.count)
    }

    @Test func everyCategoryHasEntries() {
        #expect(Set(Self.records.map(\.category)) == Set(EmojiCategory.allCases))
    }

    @Test func everyEntryHasAName() {
        #expect(Self.records.allSatisfy { !$0.name.isEmpty && !$0.value.isEmpty })
    }

    @Test func thumbsUpFindsTheBaseEmojiFirst() {
        #expect(results("thumbs up").first == "👍")
    }

    @Test func commandFindsTheCommandKeyInTheFirstFive() {
        #expect(results("command").prefix(5).contains("⌘"))
    }

    @Test func flagMatchesAtLeast250Entries() {
        #expect(results("flag").count >= 250)
    }

    @Test func emptyQueryStartsWithSmileys() {
        #expect(index.sections(for: "", frecency: []).first?.kind == .category(.smileysAndEmotion))
    }
}
