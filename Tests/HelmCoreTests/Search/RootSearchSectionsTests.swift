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
}
