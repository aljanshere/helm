import Foundation

public struct EmojiSection: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case frequentlyUsed, category(EmojiCategory), results
    }

    public let kind: Kind
    public let records: [EmojiRecord]
}

public struct EmojiIndex: Sendable {
    public static let frequentlyUsedLimit = 16

    private struct Entry: Sendable {
        let name: String
        let keywords: [String]
        let nameWords: [String]
        let allWords: [String]
    }

    /// Lower ranks first; within a rank, data order keeps a base emoji before its skin tones.
    private enum Rank: Int, Comparable {
        case exactName, exactKeyword, namePrefix, nameWords, keywordWords

        static func < (lhs: Rank, rhs: Rank) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public let records: [EmojiRecord]
    private let entries: [Entry]
    private let byValue: [String: EmojiRecord]
    private let categorySections: [EmojiSection]

    public init(records: [EmojiRecord]) {
        self.records = records
        entries = records.map { record in
            let keywords = record.keywords.map(Self.fold)
            let nameWords = Self.words(Self.fold(record.name))
            return Entry(
                name: Self.fold(record.name), keywords: keywords, nameWords: nameWords,
                allWords: nameWords + keywords.flatMap(Self.words)
            )
        }
        byValue = Dictionary(records.map { ($0.value, $0) }) { first, _ in first }
        let grouped = Dictionary(grouping: records, by: \.category)
        categorySections = EmojiCategory.allCases.compactMap { category in
            grouped[category].map { EmojiSection(kind: .category(category), records: $0) }
        }
    }

    /// An empty query lists Frequently Used, then every category; a query lists its matches in one section.
    public func sections(for query: String, frecency: [FrecencyRecord]) -> [EmojiSection] {
        let folded = Self.fold(query).trimmingCharacters(in: .whitespaces)
        guard !folded.isEmpty else {
            let frequent = frequentlyUsed(frecency)
            return (frequent.isEmpty ? [] : [EmojiSection(kind: .frequentlyUsed, records: frequent)]) + categorySections
        }
        let matches = search(folded)
        return matches.isEmpty ? [] : [EmojiSection(kind: .results, records: matches)]
    }

    private func frequentlyUsed(_ frecency: [FrecencyRecord]) -> [EmojiRecord] {
        // Frecency score rises with frecencyDate, so sorting by the date orders by score without a clock.
        let used = frecency.compactMap { record -> (EmojiRecord, Double)? in
            guard record.item.raw.hasPrefix("emoji:"),
                  let emoji = byValue[String(record.item.raw.dropFirst("emoji:".count))] else { return nil }
            return (emoji, record.frecencyDate)
        }
        return used.sorted { $0.1 > $1.1 }.prefix(Self.frequentlyUsedLimit).map(\.0)
    }

    private func search(_ query: String) -> [EmojiRecord] {
        let queryWords = Self.words(query)
        let ranked = entries.indices.compactMap { index -> (rank: Rank, index: Int)? in
            rank(entries[index], query: query, queryWords: queryWords).map { ($0, index) }
        }
        return ranked.sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }.map { records[$0.index] }
    }

    private func rank(_ entry: Entry, query: String, queryWords: [String]) -> Rank? {
        if entry.name == query { return .exactName }
        if entry.keywords.contains(query) { return .exactKeyword }
        if entry.name.hasPrefix(query) { return .namePrefix }
        guard !queryWords.isEmpty else { return nil }
        if Self.prefixesAll(queryWords, in: entry.nameWords) { return .nameWords }
        if Self.prefixesAll(queryWords, in: entry.allWords) { return .keywordWords }
        return nil
    }

    private static func prefixesAll(_ queryWords: [String], in words: [String]) -> Bool {
        queryWords.allSatisfy { queryWord in words.contains { $0.hasPrefix(queryWord) } }
    }

    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "\u{2019}", with: "'")
    }

    static func words(_ text: String) -> [String] {
        text.split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
    }
}
