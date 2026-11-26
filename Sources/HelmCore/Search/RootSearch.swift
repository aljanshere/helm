import Foundation

public enum SectionKind: Equatable, Sendable {
    case translate, calculator, color, favorites, suggestions, commands, applications, results
    /// Spotlight's files and folders whose name holds the query, or the children of a typed path's folder.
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
    public static let fileLimit = 8
    /// Shorter queries match too many names to be worth a Spotlight query.
    public static let fileQueryMinLength = 3

    private let matcher: Matcher
    /// The cached currency rates the Calculator row converts with. Nil hides currency rows.
    public var rates: CurrencyRates?
    /// Spotlight's results for this query or an earlier one; only the names that hold the query show.
    public var files: [FileResult] = []
    /// The Translate card's outcomes; a query with none yet shows a card still translating.
    public var translations = TranslationCache()
    /// The source picked on the Translate card; `follow(_:)` drops it once the card's text changes.
    public var sourcePick: SourcePick?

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

    /// Called with each new query before `sections`: a card whose text is not the picked one drops the pick, so
    /// editing the text goes back to detection and typing it again does not bring the pick back. A query with no
    /// card keeps it, as "salam in turk" does on the way from "salam in turkish" to "salam in russian". An empty field
    /// drops it.
    public mutating func follow(_ query: String) {
        guard let pick = sourcePick else { return }
        let emptied = query.trimmingCharacters(in: .whitespaces).isEmpty
        let otherText = TranslateQuery(query).map { $0.text != pick.text } ?? false
        guard emptied || otherText else { return }
        sourcePick = nil
    }

    /// Picking the detected language clears the pick, so the card goes back to detection and its cached translation.
    public mutating func pickSource(_ language: TranslationLanguage, for card: TranslationCard) {
        sourcePick = language == card.detected ? nil : SourcePick(text: card.query.text, language: language)
    }

    /// The query the Translate card of this search text translates, with the picked source: a landed translation
    /// shows only while it is still this.
    public func translateQuery(for query: String) -> TranslateQuery? {
        TranslateQuery(query)?.picking(sourcePick)
    }

    /// The text root search asks Spotlight for, or nil when its `FileNameQuery` name is too short or the query names a
    /// path, whose folder lists its children instead.
    public static func fileTerm(for query: String) -> String? {
        let term = query.trimmingCharacters(in: .whitespaces)
        guard PathQuery(query, home: FileManager.default.homeDirectoryForCurrentUser) == nil else { return nil }
        return FileNameQuery(term).name.count >= fileQueryMinLength ? term : nil
    }

    /// Spotlight matched `*term*` on the name, so a result for an earlier, shorter query still shows when its name
    /// holds the new term, and the section never empties while the next query runs. An app is already a Results row,
    /// and a package's `node_modules` and the caches and logs in `~/Library` would bury the files the user wrote.
    /// iCloud Drive lives in `~/Library/Mobile Documents`, so that folder stays in.
    private func listedFiles(for query: String) -> [FileResult] {
        guard let term = Self.fileTerm(for: query) else { return [] }
        let typed = FileNameQuery(term)
        let held = files.filter { file in
            file.name.range(of: typed.name, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                && typed.holds(file)
                && file.url.pathExtension != "app" && !file.url.pathComponents.contains("node_modules")
                && (!"\(file.parentPath)/".hasPrefix("~/Library/")
                    || file.parentPath.hasPrefix("~/Library/Mobile Documents/"))
        }
        return Array(FileRanker.rank(held, query: typed.name).prefix(Self.fileLimit))
    }

    private func fileSection(for query: String) -> ResultSection {
        ResultSection(kind: .files, title: "Files", rows: listedFiles(for: query).map(RootItem.init(file:)))
    }

    /// Takes the files the running search found so far, and returns whether the section lists one of them. The first
    /// rows of a search are few, so until its last rows land, the files the section listed before stay with them:
    /// the section never shrinks and grows again while rows arrive.
    public mutating func land(_ found: [FileResult], isLast: Bool, for query: String) -> Bool {
        let listed = isLast ? [] : listedFiles(for: query)
        files = found
        let listsFound = !listedFiles(for: query).isEmpty
        let urls = Set(found.map(\.url))
        files += listed.filter { !urls.contains($0.url) }
        return listsFound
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
        // System Settings pages show only once used or typed for, so they never bury the commands.
        let isCommand: (RootItem) -> Bool = { if case .systemSetting = $0.kind { false } else { !isApplication($0) } }
        return [
            ResultSection(kind: .favorites, title: "Favorites", rows: favorites),
            ResultSection(kind: .suggestions, title: "Suggestions", rows: suggestions),
            ResultSection(kind: .commands, title: "Commands", rows: rest.filter(isCommand)),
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
        // A Calculator answer wins, so a clock or unit query whose last word reads as a language stays one row.
        let parsed = calculation.rows.isEmpty ? translateQuery(for: query) : nil
        let translation = parsed.flatMap(translateSection)
        let resultSection = ResultSection(kind: .results, title: "Results", rows: ranked)
        let sections = [translation, calculation, color, resultSection, fileSection(for: query), fallbacks]
        return sections.compactMap { $0 }.filter { !$0.rows.isEmpty }
    }

    private func translateSection(for parsed: TranslateQuery) -> ResultSection? {
        let outcome = translations[parsed]
        guard outcome != .sameLanguage else { return nil }
        let detecting = TranslateQuery(text: parsed.text, target: parsed.target)
        let detected = TranslationCard(query: detecting, outcome: translations[detecting]).source
        let card = TranslationCard(query: parsed, outcome: outcome, detected: detected)
        return ResultSection(kind: .translate, title: "Translate", rows: [RootItem(translation: card)])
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
