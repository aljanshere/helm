import Foundation
import HelmCore
import Testing

struct RootSearchSectionsTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let search = RootSearch()

    private static func app(_ name: String) -> RootItem {
        RootItem(app: AppRecord(
            bundleID: "test.\(name.lowercased())", url: URL(fileURLWithPath: "/Applications/\(name).app"),
            name: name, displayName: name
        ))
    }

    private static func command(_ title: String) -> RootItem {
        RootItem(command: Command(id: CommandID("helm.\(title.lowercased())"), title: title, icon: .symbol("star")))
    }

    private let apps = ["Safari", "Calculator", "Chess", "Calendar", "Notes", "Maps", "Mail", "Music"].map(app)
    private let commands = ["Search Files", "Clipboard History"].map(command)

    private func frecency(_ visitsByTitle: [String: Int]) -> [ItemID: FrecencyRecord] {
        let items = apps + commands
        return Dictionary(uniqueKeysWithValues: visitsByTitle.compactMap { title, count in
            items.first { $0.title == title }.map { item in
                let record = (0..<count).reduce(nil as FrecencyRecord?) { record, _ in
                    FrecencyRecord.visit(record, item: item.id, term: "", at: now)
                }
                return (item.id, record ?? FrecencyRecord.visit(nil, item: item.id, term: "", at: now))
            }
        })
    }

    private func titles(_ sections: [ResultSection]) -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: sections.map { ($0.title, $0.rows.map(\.title)) })
    }

    @Test func emptyQueryShowsCommandsThenApplicationsInAToZOrder() {
        let sections = search.sections(for: "", items: apps + commands, frecency: [:], now: now)
        #expect(sections.map(\.title) == ["Commands", "Applications"])
        #expect(titles(sections)["Commands"] == ["Clipboard History", "Search Files"])
        #expect(titles(sections)["Applications"] == [
            "Calculator", "Calendar", "Chess", "Mail", "Maps", "Music", "Notes", "Safari"
        ])
    }

    @Test func emptyQueryListsQuicklinksWithTheCommands() {
        let quicklink = RootItem(
            quicklink: Quicklink(id: QuicklinkID("q"), name: "Docs", link: "https://a.example"), icon: .symbol("link")
        )
        let sections = search.sections(for: "", items: apps + commands + [quicklink], frecency: [:], now: now)
        #expect(titles(sections)["Commands"] == ["Clipboard History", "Docs", "Search Files"])
        #expect(titles(sections)["Applications"]?.contains("Docs") == false)
        #expect(quicklink.kind.typeLabel == "Quicklink")
    }

    @Test func suggestionsHoldAtMostFiveVisitedItemsByFrecencyAndNoItemShowsTwice() {
        let visits = ["Chess": 3, "Maps": 2, "Mail": 1, "Music": 1, "Notes": 1, "Search Files": 4, "Safari": 1]
        let sections = search.sections(for: "", items: apps + commands, frecency: frecency(visits), now: now)

        #expect(sections.map(\.title) == ["Suggestions", "Commands", "Applications"])
        #expect(titles(sections)["Suggestions"] == ["Search Files", "Chess", "Maps", "Mail", "Music"])
        let shown = sections.flatMap(\.rows).map(\.id)
        #expect(shown.count == Set(shown).count)
        #expect(Set(shown) == Set((apps + commands).map(\.id)))
    }

    @Test func itemsWhoseScoreDecayedToOneAreNotSuggested() {
        let sections = search.sections(
            for: "", items: apps, frecency: frecency(["Chess": 1]), now: now.addingTimeInterval(400 * 86_400)
        )
        #expect(sections.map(\.title) == ["Applications"])
    }

    @Test func typedQueryShowsOneResultsSection() {
        let sections = search.sections(for: "saf", items: apps + commands, frecency: [:], now: now)
        #expect(sections.map(\.title) == ["Results"])
        #expect(sections.first?.rows.first?.title == "Safari")
    }

    @Test func queryThatMatchesNothingShowsNoSections() {
        #expect(search.sections(for: "zzqxj", items: apps + commands, frecency: [:], now: now).isEmpty)
    }

    @Test(arguments: [
        ("ş", "Şəkil"), ("şəkil", "Şəkil"), ("ğalib", "Ğalib"), ("əlifba", "Əlifba"), ("internet", "İnternet"),
        ("cay", "Çay")
    ])
    func findsTitlesThatStartWithAzerbaijaniLetters(query: String, title: String) {
        let items = ["Şəkil", "Ğalib", "Əlifba", "İnternet", "Çay"].map(Self.app)
        let sections = search.sections(for: query, items: items, frecency: [:], now: now)
        #expect(sections.first?.rows.first?.title == title)
    }

    @Test(arguments: ["safari ", "safari  ", "notes "])
    func spaceAfterAFullTitleKeepsThatTitleFirst(query: String) {
        let items = apps + [Self.app("Safari Technology Preview")]
        let sections = search.sections(for: query, items: items, frecency: [:], now: now)
        #expect(sections.first?.rows.first?.title == query.trimmingCharacters(in: .whitespaces).capitalized)
    }

    @Test func itemOpenedFromAQueryRanksFirstForThatQuery() throws {
        let before = search.sections(for: "c", items: apps, frecency: [:], now: now)
        #expect(before.first?.rows.first?.title != "Chess")

        let chess = try #require(apps.first { $0.title == "Chess" })
        let learned = FrecencyRecord.visit(nil, item: chess.id, term: "c", at: now)
        let after = search.sections(for: "c", items: apps, frecency: [chess.id: learned], now: now)
        #expect(after.first?.rows.first?.title == "Chess")
    }

    private func item(_ title: String) throws -> RootItem {
        try #require((apps + commands).first { $0.title == title })
    }

    @Test func favoritesComeFirstInFavoriteOrderAndShowNowhereElse() throws {
        let chess = try item("Chess")
        let mail = try item("Mail")
        let preferences = [
            chess.id: ItemPreferences(item: chess.id, favoriteOrder: 2),
            mail.id: ItemPreferences(item: mail.id, favoriteOrder: 1)
        ]
        let sections = search.sections(
            for: "", items: apps + commands, frecency: frecency(["Chess": 3]), preferences: preferences, now: now
        )
        #expect(sections.map(\.title) == ["Favorites", "Commands", "Applications"])
        #expect(titles(sections)["Favorites"] == ["Mail", "Chess"])
        let shown = sections.flatMap(\.rows).map(\.id)
        #expect(shown.count == Set(shown).count)
    }

    @Test func itemsBoundToAHotkeyAreNotSuggested() throws {
        let chess = try item("Chess")
        let preferences = [chess.id: ItemPreferences(item: chess.id, hotkey: KeyCombo("ctrl+opt+cmd+f17"))]
        let sections = search.sections(
            for: "", items: apps, frecency: frecency(["Chess": 3, "Maps": 1]), preferences: preferences, now: now
        )
        #expect(titles(sections)["Suggestions"] == ["Maps"])
    }

    @Test func disabledItemsLeaveEverySection() throws {
        let chess = try item("Chess")
        let preferences = [chess.id: ItemPreferences(item: chess.id, favoriteOrder: 1, isEnabled: false)]
        let root = search.sections(
            for: "", items: apps, frecency: frecency(["Chess": 3]), preferences: preferences, now: now
        )
        #expect(!root.flatMap(\.rows).contains { $0.id == chess.id })
        let typed = search.sections(for: "chess", items: apps, frecency: [:], preferences: preferences, now: now)
        #expect(!typed.flatMap(\.rows).contains { $0.id == chess.id })
    }

    @Test(arguments: ["cc", "c", "CC"])
    func anAliasOrItsPrefixPutsItsItemFirst(query: String) throws {
        let calculator = try item("Calculator")
        let preferences = [calculator.id: ItemPreferences(item: calculator.id, alias: Alias("cc"))]
        let sections = search.sections(
            for: query, items: apps + [Self.app("C")], frecency: frecency(["Chess": 5]), preferences: preferences,
            now: now
        )
        let first = sections.first?.rows.first?.title
        #expect(first == (query == "c" ? "C" : "Calculator"))
        #expect(sections.first?.rows.dropFirst(query == "c" ? 1 : 0).first?.title == "Calculator")
    }

    @Test func anAliasMatchesItsItemEvenWhenNoOtherFieldDoes() throws {
        let calculator = try item("Calculator")
        let preferences = [calculator.id: ItemPreferences(item: calculator.id, alias: Alias("zq"))]
        let sections = search.sections(for: "zq", items: apps, frecency: [:], preferences: preferences, now: now)
        #expect(sections.first?.rows.map(\.title) == ["Calculator"])
    }

    @Test func anExpressionShowsACalculatorRowFirst() throws {
        let sections = search.sections(for: " 2+2*3 ", items: apps + commands, frecency: [:], now: now)
        #expect(sections.first?.kind == .calculator)
        let row = try #require(sections.first?.rows.first)
        #expect(row.title == "2+2*3")
        guard case .calculator(let result) = row.kind else { throw CalculatorRowMissing() }
        #expect(result.answer == "8")
    }

    @Test(arguments: ["1", "(2+3", "saf"])
    func aLoneNumberOrNonExpressionShowsNoCalculatorRow(query: String) {
        let sections = search.sections(for: query, items: apps + commands, frecency: [:], now: now)
        #expect(!sections.contains { $0.kind == .calculator })
    }

    @Test func aResultsTitleStartingWithTheQueryHidesTheCalculatorRow() {
        let link = Quicklink(id: QuicklinkID("g"), name: "3*3 grid", link: "https://a.example")
        let grid = RootItem(quicklink: link, icon: .symbol("link"))
        let sections = search.sections(for: "3*3", items: apps + [grid], frecency: [:], now: now)
        #expect(sections.first?.kind == .results)
        #expect(sections.first?.rows.first?.title == "3*3 grid")
        let shown = search.sections(for: "3*4", items: apps + [grid], frecency: [:], now: now)
        #expect(shown.first?.kind == .calculator)
    }

    @Test func anAliasStartingWithTheQueryHidesTheCalculatorRow() throws {
        let chess = try item("Chess")
        let preferences = [chess.id: ItemPreferences(item: chess.id, alias: Alias("2 x 3 board"))]
        let hidden = search.sections(for: "2 x 3", items: apps, frecency: [:], preferences: preferences, now: now)
        #expect(hidden.first?.kind == .results)
        #expect(hidden.first?.rows.first?.title == "Chess")
        let shown = search.sections(for: "2 x 3", items: apps, frecency: [:], now: now)
        #expect(shown.first?.kind == .calculator)
    }

    @Test func anAliasMatchingTheQueryHidesTheCalculatorRowWithATrailingSpace() throws {
        let chess = try item("Chess")
        let preferences = [chess.id: ItemPreferences(item: chess.id, alias: Alias("2x2"))]
        let sections = search.sections(for: "2x2 ", items: apps, frecency: [:], preferences: preferences, now: now)
        #expect(!sections.contains { $0.kind == .calculator })
    }

    @Test func aTypedColorShowsItsOwnSectionAboveResults() {
        let notes = RootItem(
            quicklink: Quicklink(id: QuicklinkID("n"), name: "#4FA3F8 notes", link: "https://a.example"),
            icon: .symbol("link")
        )
        let sections = search.sections(for: "#4FA3F8", items: apps + [notes], frecency: [:], now: now)
        #expect(sections.map(\.title) == ["Color", "Results"])
        #expect(sections.first?.rows.map(\.kind.typeLabel) == ["Color"])
        #expect(sections.first?.rows.first?.title == "#4FA3F8")
        #expect(titles(sections)["Results"] == ["#4FA3F8 notes"])
    }

    @Test(arguments: ["#ggg", "chess", ""])
    func aQueryThatIsNoColorShowsNoColorSection(query: String) {
        let sections = search.sections(for: query, items: apps, frecency: [:], now: now)
        #expect(!sections.contains { $0.kind == .color })
    }

    @Test(arguments: ["2+2*3", "#4FA3F8"])
    func anInlineQueryShowsOnlyItsOwnSection(query: String) {
        let kinds = search.sections(for: query, items: apps, frecency: [:], now: now).map(\.kind)
        #expect(kinds.contains(.calculator) != kinds.contains(.color))
    }
}

private struct CalculatorRowMissing: Error {}
