import Foundation
import HelmCore
import Testing

struct SettingsPageTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func rootTitles(_ query: String, apps: [String] = []) -> [String] {
        let items = apps.map { name in
            RootItem(app: AppRecord(
                bundleID: "test.\(name)", url: URL(fileURLWithPath: "/Applications/\(name).app"), name: name,
                displayName: name
            ))
        } + (SettingsPage.table + ["Clipboard History", "AI Chat"].map { title in
            Command(id: CommandID("test.\(title)"), title: title, icon: .symbol("star"))
        }).map(RootItem.init(command:))
        return RootSearch().sections(for: query, items: items, frecency: [:], now: now).flatMap(\.rows).map(\.title)
    }

    @Test func rootSearchForSettingListsSettingsFirstThenEveryPage() {
        let titles = rootTitles("setting", apps: ["System Settings"])
        #expect(titles.first == "Settings")
        #expect(Set(titles).isSuperset(of: SettingsPage.allCases.map { "\($0.title) Settings" }))
    }

    @Test func aPageCommandNeverTakesAFeatureCommandsExactTitle() {
        #expect(rootTitles("clipboard history").first == "Clipboard History")
    }

    @Test(arguments: SettingsPage.allCases)
    func eachPageCommandOpensItsPage(page: SettingsPage) {
        #expect(SettingsPage(page.id) == page)
    }

    @Test(arguments: SettingsPage.allCases)
    func eachPageCommandShowsItsSidebarTile(page: SettingsPage) {
        let command = SettingsPage.table.first { $0.id == page.id }
        #expect(command?.icon == page.icon)
        guard case .tile = page.icon else {
            Issue.record("\(page) has no tile")
            return
        }
    }

    @Test func idsAreUniqueAndOutsideIdsMatchNoPage() {
        #expect(CommandRegistry(tables: [SettingsPage.table]).commands.count == SettingsPage.allCases.count + 1)
        #expect(SettingsPage(SettingsPage.openID) == nil)
    }

    @Test func sidebarSearchFindsAPageByASettingOnIt() {
        #expect(SettingsPage.matching("") == SettingsPage.allCases)
        #expect(SettingsPage.matching("hotkey") == [.general, .commands])
        #expect(SettingsPage.matching("caps") == [.hyperKey])
        #expect(SettingsPage.matching("reverse") == [.mouseScrolling])
        #expect(SettingsPage.matching("api key") == [.aiChat])
        #expect(SettingsPage.matching("zebra").isEmpty)
    }

    @Test func historyGoesBackAndForwardAndAShowDropsTheForwardPages() {
        var history = SettingsHistory()
        #expect(!history.canGoBack)
        history.show(.aiChat)
        history.show(.clipboard)
        history.goBack()
        #expect(history.current == .aiChat)
        #expect(history.canGoForward)
        history.goForward()
        #expect(history.current == .clipboard)
        history.goBack()
        history.show(.snippets)
        #expect(!history.canGoForward)
        history.goBack()
        history.goBack()
        #expect(history.current == .general)
        history.goBack()
        #expect(history.current == .general)
    }

    @Test func showingTheCurrentPageAddsNoHistory() {
        var history = SettingsHistory(.aiChat)
        history.show(.aiChat)
        #expect(!history.canGoBack)
    }
}
