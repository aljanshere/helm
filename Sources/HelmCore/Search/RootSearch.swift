import Foundation

public enum SectionKind: Sendable {
    case suggestions, commands, applications, results
}

public struct ResultSection: Sendable {
    public let kind: SectionKind
    public let title: String
    public let rows: [RootItem]
}

public struct RootSearch: Sendable {
    static let suggestionLimit = 5

    private let matcher: Matcher

    public init(matcher: Matcher = Matcher()) {
        self.matcher = matcher
    }

    /// Empty sections are left out, and no item shows twice.
    public func sections(
        for query: String, items: [RootItem], frecency: [ItemID: FrecencyRecord], now: Date
    ) -> [ResultSection] {
        Matcher.normalize(query).isEmpty
            ? rootSections(items: items, frecency: frecency, now: now)
            : results(for: query, items: items, frecency: frecency, now: now)
    }

    private func rootSections(items: [RootItem], frecency: [ItemID: FrecencyRecord], now: Date) -> [ResultSection] {
        let scored = items.compactMap { item in
            frecency[item.id].map { (item: item, score: $0.score(at: now)) }
        }.filter { $0.score > 1 }
        let suggestions = scored.sorted { lhs, rhs in
            lhs.score != rhs.score ? lhs.score > rhs.score : isAlphabetical(lhs.item, rhs.item)
        }.prefix(Self.suggestionLimit).map(\.item)
        let suggested = Set(suggestions.map(\.id))
        let rest = items.filter { !suggested.contains($0.id) }.sorted(by: isAlphabetical)
        let isCommand: (RootItem) -> Bool = { if case .command = $0.kind { true } else { false } }
        return [
            ResultSection(kind: .suggestions, title: "Suggestions", rows: suggestions),
            ResultSection(kind: .commands, title: "Commands", rows: rest.filter(isCommand)),
            ResultSection(kind: .applications, title: "Applications", rows: rest.filter { !isCommand($0) })
        ].filter { !$0.rows.isEmpty }
    }

    private func results(
        for query: String, items: [RootItem], frecency: [ItemID: FrecencyRecord], now: Date
    ) -> [ResultSection] {
        let ranked = matcher.matches(for: query, in: items).map { item, match in
            let record = frecency[item.id]
            let term = record?.searchTermMatch(query, at: now)
            let key = RankKey(
                exactSearchTerm: term == .exact,
                exactTitle: item.title.compare(
                    query.drop { $0 == " " }, options: [.caseInsensitive, .diacriticInsensitive]
                ) == .orderedSame,
                searchTermPrefix: term == .prefix,
                fuzzyScore: match.score,
                frecency: record?.score(at: now) ?? 1,
                typePriority: item.kind.typePriority,
                collationKey: item.title
            )
            return (item: item, key: key)
        }.sorted { $0.key < $1.key }
        guard !ranked.isEmpty else { return [] }
        return [ResultSection(kind: .results, title: "Results", rows: ranked.map(\.item))]
    }

    private func isAlphabetical(_ lhs: RootItem, _ rhs: RootItem) -> Bool {
        lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
    }
}
