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

    /// A name match on one of the 100 most used emoji leads, so `heart` finds ❤️ (red heart) before 💘
    /// (heart with arrow), while `smile` skips 😼 (cat with wry smile) for keyword matches.
    private static let commonRankLimit = 100

    private struct Entry: Sendable {
        let name: String
        let keywords: [String]
        let nameWords: [String]
        let allWords: [String]
        let isCommon: Bool
    }

    /// Lower matches first.
    private enum Match: Int, Comparable {
        case exactName, commonName, namePrefix, exactKeyword, nameWords, keywordWords

        static func < (lhs: Match, rhs: Match) -> Bool { lhs.rawValue < rhs.rawValue }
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
                allWords: nameWords + keywords.flatMap(Self.words),
                isCommon: record.rank.map { $0 < Self.commonRankLimit } ?? false
            )
        }
        byValue = Dictionary(records.map { ($0.value, $0) }) { first, _ in first }
        let grouped = Dictionary(grouping: records, by: \.category)
        categorySections = EmojiCategory.allCases.compactMap { category in
            grouped[category].map { EmojiSection(kind: .category(category), records: $0) }
        }
    }

    /// An empty query lists Frequently Used, then every category; a query lists its matches in one section. A
    /// `category` keeps only its emoji in each section and drops the sections left empty.
    public func sections(for query: String, frecency: [FrecencyRecord], category: EmojiCategory?) -> [EmojiSection] {
        let all = sections(for: query, frecency: frecency)
        guard let category else { return all }
        return all.compactMap { section in
            let records = section.records.filter { $0.category == category }
            return records.isEmpty ? nil : EmojiSection(kind: section.kind, records: records)
        }
    }

    public func sections(for query: String, frecency: [FrecencyRecord]) -> [EmojiSection] {
        let folded = Self.fold(query).trimmingCharacters(in: .whitespaces)
        guard !folded.isEmpty else {
            let frequent = frequentlyUsed(frecency)
            return (frequent.isEmpty ? [] : [EmojiSection(kind: .frequentlyUsed, records: frequent)]) + categorySections
        }
        let matches = search(folded, frecencyDates: Self.frecencyDates(frecency))
        return matches.isEmpty ? [] : [EmojiSection(kind: .results, records: matches)]
    }

    /// Frecency score rises with frecencyDate, so ordering by the date orders by score without a clock.
    private static func frecencyDates(_ frecency: [FrecencyRecord]) -> [String: Double] {
        let used = frecency.compactMap { record -> (String, Double)? in
            guard record.item.raw.hasPrefix("emoji:") else { return nil }
            return (String(record.item.raw.dropFirst("emoji:".count)), record.frecencyDate)
        }
        return Dictionary(used) { first, _ in first }
    }

    private func frequentlyUsed(_ frecency: [FrecencyRecord]) -> [EmojiRecord] {
        let used = frecency.compactMap { record -> (EmojiRecord, Double)? in
            guard record.item.raw.hasPrefix("emoji:"),
                  let emoji = byValue[String(record.item.raw.dropFirst("emoji:".count))] else { return nil }
            return (emoji, record.frecencyDate)
        }
        return used.sorted { $0.1 > $1.1 }.prefix(Self.frequentlyUsedLimit).map(\.0)
    }

    /// Emoji I used come first by frecency. The rest go by match, then Unicode's frequency rank, then data
    /// order, which keeps a base emoji before its unranked skin tones.
    private func search(_ query: String, frecencyDates: [String: Double]) -> [EmojiRecord] {
        let queryWords = Self.words(query)
        let matched = entries.indices.compactMap { index -> (match: Match, index: Int)? in
            match(entries[index], query: query, queryWords: queryWords).map { ($0, index) }
        }
        return matched.sorted { lhs, rhs in
            let (left, right) = (records[lhs.index], records[rhs.index])
            let leftUsed = frecencyDates[left.value] ?? -.infinity
            let rightUsed = frecencyDates[right.value] ?? -.infinity
            if leftUsed != rightUsed { return leftUsed > rightUsed }
            if lhs.match != rhs.match { return lhs.match < rhs.match }
            return (left.rank ?? .max, lhs.index) < (right.rank ?? .max, rhs.index)
        }.map { records[$0.index] }
    }

    private func match(_ entry: Entry, query: String, queryWords: [String]) -> Match? {
        if entry.name == query { return .exactName }
        let namePrefix = entry.name.hasPrefix(query)
        if entry.isCommon, namePrefix || entry.nameWords.contains(query) { return .commonName }
        if namePrefix { return .namePrefix }
        if entry.keywords.contains(query) { return .exactKeyword }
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
