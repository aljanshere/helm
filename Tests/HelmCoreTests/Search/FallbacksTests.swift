import Foundation
import HelmCore
import Testing

struct FallbacksTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private static func quicklink(_ name: String, _ link: String = "https://a.example/?q={argument}") -> RootItem {
        RootItem(quicklink: Quicklink(id: QuicklinkID(name), name: name, link: link), icon: .symbol("link"))
    }

    private let google = quicklink("Search Google")
    private let named = quicklink("Open Named", #"file:///tmp/{argument name="name"}.txt"#)
    private let docs = quicklink("Docs")
    private let twoArguments = quicklink("Two", "https://a.example/{argument}/{argument}")
    private let plain = quicklink("Plain", "https://a.example/")

    private func sections(
        _ query: String, _ orders: [(RootItem, Double)], disabled: Set<ItemID> = []
    ) -> [ResultSection] {
        let preferences = Dictionary(uniqueKeysWithValues: orders.map { item, order in
            (item.id, ItemPreferences(item: item.id, isEnabled: !disabled.contains(item.id), fallbackOrder: order))
        })
        return RootSearch().sections(
            for: query, items: [google, named, docs, twoArguments], frecency: [:], preferences: preferences, now: now
        )
    }

    @Test func aQueryWithNoMatchListsTheFallbacksByFallbackOrder() {
        let result = sections("zzqxj", [(google, 2), (named, 1)])
        #expect(result.map(\.title) == ["Use \"zzqxj\" with…"])
        #expect(result.first?.kind == .fallback(term: "zzqxj"))
        #expect(result.first?.rows.map(\.title) == ["Open Named", "Search Google"])
    }

    @Test func disabledFallbacksAndItemsThatTakeNoQueryAreLeftOut() {
        let result = sections("zzqxj", [(google, 1), (named, 2), (twoArguments, 3)], disabled: [google.id])
        #expect(result.first?.rows.map(\.title) == ["Open Named"])
    }

    @Test func anItemAlreadyInResultsIsNotAFallbackRow() {
        let result = sections("open named", [(google, 1), (named, 2)])
        #expect(result.map(\.title) == ["Results", "Use \"open named\" with…"])
        #expect(result.first?.rows.map(\.title) == ["Open Named"])
        #expect(result.last?.rows.map(\.title) == ["Search Google"])
    }

    @Test func aCommandThatTakesTheQueryIsAFallbackRow() {
        let askAI = RootItem(command: Command(
            id: CommandID("helm.ask-ai"), title: "Ask AI", icon: .symbol("sparkles"), fallback: .takesQuery
        ))
        let chat = RootItem(command: Command(
            id: CommandID("helm.ai-chat"), title: "AI Chat", icon: .symbol("sparkles")
        ))
        let preferences = Dictionary(uniqueKeysWithValues: [askAI, chat].map { item in
            (item.id, ItemPreferences(item: item.id, fallbackOrder: 1))
        })
        let result = RootSearch().sections(
            for: "what is helm", items: [askAI, chat], frecency: [:], preferences: preferences, now: now
        )
        #expect(result.last?.kind == .fallback(term: "what is helm"))
        #expect(result.last?.rows.map(\.title) == ["Ask AI"])
    }

    @Test func theSettingsListShowsOnlyEnabledItemsThatTakeTheQuery() {
        let preferences = Dictionary(uniqueKeysWithValues: [(google, 2.0, false), (named, 3, true),
                                                            (twoArguments, 1, true), (plain, 4, true)]
            .map { item, order, isEnabled in
                (item.id, ItemPreferences(item: item.id, isEnabled: isEnabled, fallbackOrder: order))
            })
        let ordered = Fallbacks.ordered(items: [google, named, plain, twoArguments], preferences: preferences)
        #expect(ordered.map(\.title) == ["Open Named"])
    }

    @Test func onlyACommandThatTakesTheQueryCanBeAFallback() {
        let files = RootItem(command: Command(
            id: CommandID("helm.search-files"), title: "Search Files", icon: .symbol("doc"), fallback: .takesQuery
        ))
        let notes = RootItem(command: Command(id: CommandID("helm.notes"), title: "Notes", icon: .symbol("note")))
        let preferences = Dictionary(uniqueKeysWithValues: [files, notes].map {
            ($0.id, ItemPreferences(item: $0.id, fallbackOrder: 1))
        })
        #expect(Fallbacks.ordered(items: [files, notes], preferences: preferences).map(\.title) == ["Search Files"])
    }

    @Test func anEmptyQueryHasNoFallbackSection() {
        #expect(!sections("", [(google, 1)]).contains { if case .fallback = $0.kind { true } else { false } })
    }
}
