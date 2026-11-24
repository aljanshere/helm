import AppKit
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

    @Test(arguments: EmojiCategory.allCases)
    func everyCategorySymbolExists(category: EmojiCategory) {
        #expect(NSImage(systemSymbolName: category.symbol, accessibilityDescription: nil) != nil)
    }

    @Test func everyEntryHasAName() {
        #expect(Self.records.allSatisfy { !$0.name.isEmpty && !$0.value.isEmpty })
    }

    @Test func thumbsUpFindsTheBaseEmojiFirst() {
        #expect(results("thumbs up").first == "👍")
    }

    @Test(arguments: [
        ("cry", "😢"), ("ok", "👌"), ("heart", "❤️"), ("fire", "🔥"), ("smile", "😍"), ("thumbs", "👍")
    ])
    func commonQueryFindsTheExpectedEmojiFirst(query: String, first: String) {
        #expect(results(query).first == first)
    }

    @Test func anEmojiIUsedBeatsTheMostUsedOne() {
        let frecency = [FrecencyRecord(item: ItemID("emoji:💘"), frecencyDate: 1, searchTerms: [], openedAt: .now)]
        #expect(index.sections(for: "heart", frecency: frecency).first?.records.prefix(2).map(\.value) == ["💘", "❤️"])
    }

    @Test func frequencyRankCoversTheMostUsedEmoji() {
        let ranked = Dictionary(uniqueKeysWithValues: Self.records.compactMap { record in
            record.rank.map { ($0, record.value) }
        })
        #expect(ranked[0] == "😂" && ranked[1] == "❤️")
        #expect(ranked.count >= 1_400)
    }

    @Test(arguments: ["cry", "ok", "heart", "fire", "smile", "thumbs"])
    func skinTonesFollowTheirBaseEmoji(query: String) {
        let found = index.sections(for: query, frecency: []).first?.records ?? []
        let position = Dictionary(found.enumerated().map { ($1.name, $0) }) { first, _ in first }
        for (offset, record) in found.enumerated() where record.name.hasSuffix("skin tone") {
            let baseName = String(record.name.prefix { $0 != ":" })
            #expect(position[baseName].map { $0 < offset } ?? true, "\(record.value) before \(baseName)")
        }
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
