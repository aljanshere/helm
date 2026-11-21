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

    @Test func ranksExactNameThenCommonNameThenNamePrefixThenExactKeywordThenNameWordsThenKeywordWords() {
        let index = EmojiIndex(records: [
            EmojiRecord(value: "keywordWords", name: "zz", keywords: ["big face"], category: .math),
            EmojiRecord(value: "nameWords", name: "the face", keywords: [], category: .math),
            EmojiRecord(value: "exactKeyword", name: "zebra", keywords: ["face"], category: .math),
            EmojiRecord(value: "namePrefix", name: "face mask", keywords: [], category: .math),
            EmojiRecord(value: "rareNameWord", name: "red face", keywords: [], category: .math, rank: 100),
            EmojiRecord(value: "commonName", name: "red face", keywords: [], category: .math, rank: 99),
            EmojiRecord(value: "exactName", name: "face", keywords: [], category: .math)
        ])
        #expect(index.sections(for: "face", frecency: []).first?.records.map(\.value) == [
            "exactName", "commonName", "namePrefix", "exactKeyword", "rareNameWord", "nameWords", "keywordWords"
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

    @Test func aCategoryKeepsOnlyItsEmojiInEverySection() {
        let frecency = [used("🎉", frecencyDate: 300), used("😀", frecencyDate: 200)]
        let browse = index.sections(for: "", frecency: frecency, category: .smileysAndEmotion)
        #expect(browse.map(\.kind) == [.frequentlyUsed, .category(.smileysAndEmotion)])
        #expect(browse.map { $0.records.map(\.value) } == [["😀"], ["😀", "🙂"]])
        let search = index.sections(for: "smile", frecency: [], category: .smileysAndEmotion)
        #expect(search.map { $0.records.map(\.value) } == [["😀", "🙂"]])
        #expect(index.sections(for: "tada", frecency: [], category: .flags).isEmpty)
        #expect(index.sections(for: "", frecency: [], category: nil) == index.sections(for: "", frecency: []))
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

    @Test func resetRankingDropsOnlyThatEmojiFromFrequentlyUsed() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "helm-emoji-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = FrecencyRecord(
            item: ItemID("app:com.apple.Chess"), frecencyDate: 900, searchTerms: ["c"], openedAt: .now
        )
        let repository = try FrecencyRepository(HelmDatabase.open(in: folder))
        let emoji = [used("👍", frecencyDate: 100), used("🎉", frecencyDate: 200), used("⌘", frecencyDate: 300)]
        for record in emoji + [app] {
            try await repository.save(record)
        }

        try await repository.delete(ItemID("emoji:🎉"))

        let reopened = try FrecencyRepository(HelmDatabase.open(in: folder)).all()
        #expect(Set(reopened.keys) == [app.item, ItemID("emoji:👍"), ItemID("emoji:⌘")])
        let sections = index.sections(for: "", frecency: Array(reopened.values))
        #expect(sections.first?.kind == .frequentlyUsed)
        #expect(sections.first?.records.map(\.value) == ["⌘", "👍"])
        #expect(sections.contains { $0.records.contains { $0.value == "🎉" } })
    }

    @Test func frequentlyUsedKeepsTheTopSixteen() {
        let records = (0..<20).map { EmojiRecord(value: "\($0)", name: "n\($0)", keywords: [], category: .math) }
        let frecency = records.map { used($0.value, frecencyDate: Double($0.value) ?? 0) }
        let first = EmojiIndex(records: records).sections(for: "", frecency: frecency).first
        #expect(first?.records.map(\.value) == (4..<20).reversed().map(String.init))
    }

    @Test func usedEmojiComeFirstByFrecency() {
        #expect(results("thumbs", frecency: [used("👍🏽", frecencyDate: 900)]) == ["👍🏽", "👍"])
        #expect(results("c", frecency: [used("🎉", frecencyDate: 100), used("⌘", frecencyDate: 300)]).prefix(2)
            == ["⌘", "🎉"])
    }

    @Test func emojiIUsedBeatsAMorePopularOne() {
        let index = EmojiIndex(records: [
            EmojiRecord(value: "💘", name: "heart with arrow", keywords: ["heart"], category: .smileysAndEmotion,
                        rank: 104),
            EmojiRecord(value: "❤️", name: "red heart", keywords: ["heart"], category: .smileysAndEmotion, rank: 1)
        ])
        #expect(index.sections(for: "heart", frecency: []).first?.records.map(\.value) == ["❤️", "💘"])
        #expect(index.sections(for: "heart", frecency: [used("💘", frecencyDate: 5)]).first?.records.map(\.value)
            == ["💘", "❤️"])
    }

    @Test func frequencyRankBreaksTiesWithinAMatch() {
        let index = EmojiIndex(records: [
            EmojiRecord(value: "a", name: "alpha", keywords: ["x"], category: .math),
            EmojiRecord(value: "b", name: "beta", keywords: ["x"], category: .math, rank: 500),
            EmojiRecord(value: "c", name: "gamma", keywords: ["x"], category: .math, rank: 300)
        ])
        #expect(index.sections(for: "x", frecency: []).first?.records.map(\.value) == ["c", "b", "a"])
    }
}
