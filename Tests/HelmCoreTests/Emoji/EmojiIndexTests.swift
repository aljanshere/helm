import Foundation
import HelmCore
import Testing

struct EmojiIndexTests {
    private let index = EmojiIndex(records: [
        EmojiRecord(value: "😀", name: "grinning face", keywords: ["happy", "smile"], category: .smileysAndEmotion),
        EmojiRecord(value: "🙂", name: "slightly smiling face", keywords: ["smile"], category: .smileysAndEmotion),
        EmojiRecord(value: "👍", name: "thumbs up", keywords: ["+1", "hand", "thumb"], category: .peopleAndBody),
        EmojiRecord(value: "👍🏽", name: "thumbs up: medium skin tone", keywords: ["+1"], category: .peopleAndBody),
        EmojiRecord(value: "🎉", name: "party popper", keywords: ["celebration", "tada"], category: .activities),
        EmojiRecord(value: "🇨🇮", name: "flag: Côte d’Ivoire", keywords: ["flag"], category: .flags),
        EmojiRecord(value: "⌘", name: "command", keywords: ["cmd", "key"], category: .keys)
    ])

    private func results(_ query: String, frecency: [FrecencyRecord] = []) -> [String] {
        let sections = index.sections(for: query, frecency: frecency)
        guard let section = sections.first else { return [] }
        #expect(sections.count == 1 && section.kind == .results)
        return section.records.map(\.value)
    }

    private func used(_ value: String, frecencyDate: Double) -> FrecencyRecord {
        FrecencyRecord(item: ItemID("emoji:\(value)"), frecencyDate: frecencyDate, searchTerms: [], openedAt: .now)
    }

    @Test func nameMatchesWordPrefixesInAnyCase() {
        #expect(results("THUMBS UP") == ["👍", "👍🏽"])
        #expect(results("slight smil") == ["🙂"])
    }

    @Test func keywordMatchesWhenTheNameDoesNot() {
        #expect(results("tada") == ["🎉"])
        #expect(results("cmd") == ["⌘"])
    }

    @Test func exactNameRanksAboveKeywordAndPrefixMatches() {
        #expect(results("smile") == ["😀", "🙂"])
        #expect(results("+1") == ["👍", "👍🏽"])
        #expect(results("thumbs up: medium skin tone") == ["👍🏽"])
        #expect(results("hand") == ["👍"])
    }

    @Test func nameWordsRankAboveKeywordWords() {
        let index = EmojiIndex(records: [
            EmojiRecord(value: "a", name: "alpha", keywords: ["face"], category: .math),
            EmojiRecord(value: "b", name: "beta face", keywords: [], category: .math)
        ])
        #expect(index.sections(for: "fac", frecency: []).first?.records.map(\.value) == ["b", "a"])
    }

    @Test func ranksExactNameThenExactKeywordThenNamePrefixThenNameWordsThenKeywordWords() {
        let index = EmojiIndex(records: [
            EmojiRecord(value: "keywordWords", name: "zz", keywords: ["big face"], category: .math),
            EmojiRecord(value: "nameWords", name: "the face", keywords: [], category: .math),
            EmojiRecord(value: "namePrefix", name: "face mask", keywords: [], category: .math),
            EmojiRecord(value: "exactKeyword", name: "zebra", keywords: ["face"], category: .math),
            EmojiRecord(value: "exactName", name: "face", keywords: [], category: .math)
        ])
        #expect(index.sections(for: "face", frecency: []).first?.records.map(\.value) == [
            "exactName", "exactKeyword", "namePrefix", "nameWords", "keywordWords"
        ])
    }

    @Test func foldsDiacriticsAndCurlyApostrophes() {
        #expect(results("cote d'ivoire") == ["🇨🇮"])
    }

    @Test func noMatchReturnsNoSections() {
        #expect(index.sections(for: "zzz", frecency: []).isEmpty)
    }

    @Test func emptyQueryListsCategoriesInOrderWithoutFrequentlyUsed() {
        let kinds = index.sections(for: "  ", frecency: []).map(\.kind)
        #expect(kinds == [
            .category(.smileysAndEmotion), .category(.peopleAndBody), .category(.activities), .category(.flags),
            .category(.keys)
        ])
    }

    @Test func frequentlyUsedComesFirstOrderedByFrecency() {
        let frecency = [
            used("👍", frecencyDate: 100),
            used("🎉", frecencyDate: 300),
            FrecencyRecord(item: ItemID("app:com.apple.Chess"), frecencyDate: 900, searchTerms: [], openedAt: .now),
            used("🦖", frecencyDate: 800),
            used("⌘", frecencyDate: 200)
        ]
        let first = index.sections(for: "", frecency: frecency).first
        #expect(first?.kind == .frequentlyUsed)
        #expect(first?.records.map(\.value) == ["🎉", "⌘", "👍"])
    }

    @Test func frequentlyUsedKeepsTheTopSixteen() {
        let records = (0..<20).map { EmojiRecord(value: "\($0)", name: "n\($0)", keywords: [], category: .math) }
        let frecency = records.map { used($0.value, frecencyDate: Double($0.value) ?? 0) }
        let first = EmojiIndex(records: records).sections(for: "", frecency: frecency).first
        #expect(first?.records.map(\.value) == (4..<20).reversed().map(String.init))
    }

    @Test func searchIgnoresFrecency() {
        #expect(results("thumbs", frecency: [used("👍🏽", frecencyDate: 900)]) == ["👍", "👍🏽"])
    }
}
