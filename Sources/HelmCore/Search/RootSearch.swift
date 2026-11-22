import Foundation

public enum SectionKind: Equatable, Sendable {
    case calculator, color, favorites, suggestions, commands, applications, results
    /// The children of a typed path's folder.
    case files
    case fallback(term: String)
}

public struct ResultSection: Sendable {
    public let kind: SectionKind
    public let title: String
    public let rows: [RootItem]

    public init(kind: SectionKind, title: String, rows: [RootItem]) {
        self.kind = kind
        self.title = title
        self.rows = rows
    }
}

public struct RootSearch: Sendable {
    static let suggestionLimit = 5

    private let matcher: Matcher
    /// The cached currency rates the Calculator row converts with. Nil hides currency rows.
    public var rates: CurrencyRates?

    public init(matcher: Matcher = Matcher(), rates: CurrencyRates? = nil) {
        self.matcher = matcher
        self.rates = rates
    }

    /// Empty sections are left out, disabled items never show, and no item shows twice. `pathListing` returns a
    /// folder's children for a typed path, or nil when they are not known.
    public func sections(
        for query: String, items: [RootItem], frecency: [ItemID: FrecencyRecord],
        preferences: [ItemID: ItemPreferences] = [:], now: Date,
        pathListing: (URL) -> PathListing? = { _ in nil },
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [ResultSection] {
        let anyDisabled = preferences.values.contains { !$0.isEnabled }
        let enabled = anyDisabled ? items.filter { preferences[$0.id]?.isEnabled ?? true } : items
        // A typed path shows its matching children on top; the other items and the inline rows stay out.
        if let path = PathQuery(query, home: home) {
            let listing = pathListing(path.folder)
            var rows = (listing?.rank(prefix: path.prefix) ?? []).map { entry in
                RootItem(file: FileResult(url: entry.url, lastUsed: entry.modified, home: home))
            }
            // An empty folder shows itself, so ↵ still opens it.
            if listing?.entries.isEmpty == true, path.prefix.isEmpty {
                rows = [RootItem(file: FileResult(url: path.folder, lastUsed: nil, home: home))]
            }
            let term = query.trimmingCharacters(in: .whitespaces)
            let fallbacks = Fallbacks.section(term: term, items: enabled, preferences: preferences, results: [])
            return ([ResultSection(kind: .files, title: "Files", rows: rows), fallbacks].compactMap { $0 })
                .filter { !$0.rows.isEmpty }
        }
        return Matcher.normalize(query).isEmpty
            ? rootSections(items: enabled, frecency: frecency, preferences: preferences, now: now)
            : results(for: query, items: enabled, frecency: frecency, preferences: preferences, now: now)
    }

    private func rootSections(
        items: [RootItem], frecency: [ItemID: FrecencyRecord], preferences: [ItemID: ItemPreferences], now: Date
    ) -> [ResultSection] {
        let favorites = items.compactMap { item in preferences[item.id]?.favoriteOrder.map { (item: item, order: $0) } }
            .sorted { $0.order != $1.order ? $0.order < $1.order : isAlphabetical($0.item, $1.item) }.map(\.item)
        let favored = Set(favorites.map(\.id))
        let scored = items.compactMap { item in
            frecency[item.id].map { (item: item, score: $0.score(at: now)) }
        }.filter { $0.score > 1 && !favored.contains($0.item.id) && preferences[$0.item.id]?.hotkey == nil }
        let suggestions = scored.sorted { lhs, rhs in
            lhs.score != rhs.score ? lhs.score > rhs.score : isAlphabetical(lhs.item, rhs.item)
        }.prefix(Self.suggestionLimit).map(\.item)
        let shown = favored.union(suggestions.map(\.id))
        let rest = items.filter { !shown.contains($0.id) }.sorted(by: isAlphabetical)
        let isApplication: (RootItem) -> Bool = { if case .application = $0.kind { true } else { false } }
        return [
            ResultSection(kind: .favorites, title: "Favorites", rows: favorites),
            ResultSection(kind: .suggestions, title: "Suggestions", rows: suggestions),
            ResultSection(kind: .commands, title: "Commands", rows: rest.filter { !isApplication($0) }),
            ResultSection(kind: .applications, title: "Applications", rows: rest.filter(isApplication))
        ].filter { !$0.rows.isEmpty }
    }

    private func results(
        for query: String, items: [RootItem], frecency: [ItemID: FrecencyRecord],
        preferences: [ItemID: ItemPreferences], now: Date
    ) -> [ResultSection] {
        let normalized = Matcher.normalize(query)
        let aliasHits = Dictionary(uniqueKeysWithValues: preferences.values.compactMap { preferences in
            preferences.alias.flatMap { alias in
                alias.text.hasPrefix(normalized) ? (preferences.item, alias.text == normalized) : nil
            }
        })
        var matches = matcher.matches(for: query, in: items)
        if !aliasHits.isEmpty {
            let matched = Set(matches.map(\.item.id))
            matches += items.filter { aliasHits[$0.id] != nil && !matched.contains($0.id) }.map { item in
                (item: item, match: Match(field: .alias, score: 0))
            }
        }
        let ranked = matches.map { item, match in
            let record = frecency[item.id]
            let term = record?.searchTermMatch(query, at: now)
            let exactAlias = aliasHits[item.id]
            let key = RankKey(
                exactAlias: exactAlias == true,
                exactSearchTerm: term == .exact,
                exactTitle: item.title.compare(
                    query.drop { $0 == " " }, options: [.caseInsensitive, .diacriticInsensitive]
                ) == .orderedSame,
                aliasPrefix: exactAlias != nil,
                searchTermPrefix: term == .prefix,
                fuzzyScore: match.score,
                frecency: record?.score(at: now) ?? 1,
                typePriority: item.kind.typePriority,
                collationKey: item.title
            )
            return (item: item, key: key)
        }.sorted { $0.key < $1.key }.map(\.item)
        let term = query.trimmingCharacters(in: .whitespaces)
        let fallbacks = Fallbacks.section(term: term, items: items, preferences: preferences, results: ranked)
        let calculation = calculator(for: term, results: ranked, items: items, preferences: preferences, now: now)
        let color = ColorValue(query).map { ResultSection(kind: .color, title: "Color", rows: [RootItem(color: $0)]) }
        return ([calculation, color, ResultSection(kind: .results, title: "Results", rows: ranked), fallbacks]
            .compactMap { $0 })
            .filter { !$0.rows.isEmpty }
    }

    /// Hidden when a Results title or alias starts with the query, so "3*3" still finds a "3*3 grid" quicklink.
    private func calculator(
        for term: String, results: [RootItem], items: [RootItem], preferences: [ItemID: ItemPreferences], now: Date
    ) -> ResultSection {
        let empty = ResultSection(kind: .calculator, title: "Calculator", rows: [])
        guard let result = Calculator.evaluate(term, rates: rates, now: now) else { return empty }
        // The trimmed term, so "2x2 " is still shadowed by the alias "2x2", which Results drops for the space.
        let normalized = Matcher.normalize(term)
        let shadowed = items.contains { preferences[$0.id]?.alias?.text.hasPrefix(normalized) == true }
            || results.contains { item in
                item.title.range(of: term, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil
            }
        guard !shadowed else { return empty }
        return ResultSection(kind: .calculator, title: "Calculator", rows: [RootItem(expression: term, result: result)])
    }

    private func isAlphabetical(_ lhs: RootItem, _ rhs: RootItem) -> Bool {
        lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
    }
}
