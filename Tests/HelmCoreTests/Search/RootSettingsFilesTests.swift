import Foundation
import HelmCore
import Testing

struct RootSettingsFilesTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let home = URL(fileURLWithPath: "/Users/al")

    private static let loginItems = RootItem(systemSetting: SystemSettingsPane(
        id: "com.apple.LoginItems-Settings.extension", title: "Login Items", keywords: ["Login Items & Extensions"],
        bundle: URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions/LoginItems.appex")
    ))
    private static let terminal = RootItem(app: AppRecord(
        bundleID: "com.apple.Terminal", url: URL(fileURLWithPath: "/Applications/Terminal.app"), name: "Terminal",
        displayName: "Terminal"
    ))
    private static let fallback = RootItem(command: Command(
        id: CommandID("helm.search-files"), title: "Search Files", icon: .symbol("doc"), fallback: .takesQuery
    ))

    private static func file(_ path: String) -> FileResult {
        FileResult(url: URL(fileURLWithPath: path), lastUsed: nil, home: home)
    }

    private func sections(_ query: String, files: [FileResult] = []) -> [ResultSection] {
        let preferences = [Self.fallback.id: ItemPreferences(item: Self.fallback.id, fallbackOrder: 0)]
        var search = RootSearch()
        search.files = files
        return search.sections(
            for: query, items: [Self.loginItems, Self.terminal, Self.fallback], frecency: [:],
            preferences: preferences, now: now
        )
    }

    @Test func aSettingsPageIsAResultLabeledSystemSetting() {
        let row = sections("login items").first { $0.kind == .results }?.rows.first
        #expect(row?.title == "Login Items")
        #expect(row?.subtitle == "System Settings")
        #expect(row?.kind.typeLabel == "System Setting")
    }

    @Test func aSettingsPageIsFoundByItsOtherName() {
        #expect(sections("extensions").first { $0.kind == .results }?.rows.map(\.title) == ["Login Items"])
    }

    @Test func settingsPagesStayOutOfTheEmptyQueryLists() {
        let rows = RootSearch().sections(for: "", items: [Self.loginItems, Self.terminal], frecency: [:], now: now)
            .flatMap(\.rows).map(\.title)
        #expect(rows == ["Terminal"])
    }

    @Test func filesComeAfterResultsAndBeforeTheFallbacks() {
        let found = [Self.file("/Users/al/app/login"), Self.file("/Users/al/web/login.html")]
        let kinds = sections("login", files: found).map(\.kind)
        #expect(kinds == [.results, .files, .fallback(term: "login")])
    }

    @Test func filesShowOnlyNamesThatHoldTheQueryBestMatchFirstAndAtMostEight() {
        let found = (1...10).map { Self.file("/Users/al/d\($0)/my-login-\($0).txt") }
            + [Self.file("/Users/al/x/login"), Self.file("/Users/al/x/logo.png")]
        let rows = sections("login", files: found).first { $0.kind == .files }?.rows ?? []
        #expect(rows.count == RootSearch.fileLimit)
        #expect(rows.first?.title == "login")
        #expect(rows.first?.subtitle == "~/x")
        #expect(!rows.map(\.title).contains("logo.png"))
    }

    @Test func anEarlierQuerysFilesStayWhileTheyStillHoldTheNewQuery() {
        let earlier = [Self.file("/Users/al/a/login.py"), Self.file("/Users/al/a/logo.png")]
        let rows = sections("logi", files: earlier).first { $0.kind == .files }?.rows.map(\.title)
        #expect(rows == ["login.py"])
    }

    @Test func aOneLetterQueryAsksForNoFiles() {
        #expect(RootSearch.fileTerm(for: " l ") == nil)
        #expect(RootSearch.fileTerm(for: " lo ") == "lo")
        #expect(!sections("l", files: [Self.file("/Users/al/l.txt")]).contains { $0.kind == .files })
    }
}

struct SystemSettingsCatalogTests {
    private static func makeExtension(
        in folder: URL, name: String, id: String, displayName: String, settings: [String: Any],
        point: String = "com.apple.Settings.extension.ui"
    ) throws -> URL {
        let bundle = folder.appendingPathComponent("\(name).appex")
        try FileManager.default.createDirectory(
            at: bundle.appendingPathComponent("Contents"), withIntermediateDirectories: true
        )
        let info: [String: Any] = [
            "CFBundleIdentifier": id, "CFBundleDisplayName": displayName, "CFBundlePackageType": "XPC!",
            "EXAppExtensionAttributes": ["EXExtensionPointIdentifier": point, "SettingsExtensionAttributes": settings]
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: bundle.appendingPathComponent("Contents/Info.plist"))
        return bundle
    }

    @Test func listsEveryOpenableSettingsExtensionByItsSidebarNames() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let elsewhere = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: elsewhere)
        }
        let openable: [String: Any] = ["allowsXAppleSystemPreferencesURLScheme": true]
        _ = try Self.makeExtension(
            in: folder, name: "LoginItems", id: "com.apple.LoginItems-Settings.extension", displayName: "Login Items",
            settings: openable.merging(["alt_name": "Login Items & Extensions"]) { $1 }
        )
        _ = try Self.makeExtension(
            in: folder, name: "Wi-Fi", id: "com.apple.wifi-settings-extension", displayName: "Wi\u{2011}Fi",
            settings: openable
        )
        _ = try Self.makeExtension(
            in: folder, name: "Power", id: "com.apple.Battery-Settings.extension", displayName: "PowerPreferences",
            settings: openable.merging(["representations": [["sidebar-name": "Energy"], ["sidebar-name": "Battery"]]]) {
                $1
            }
        )
        _ = try Self.makeExtension(
            in: folder, name: "Home", id: "com.apple.Home.PrivacySettingsExtension", displayName: "Home", settings: [:]
        )
        _ = try Self.makeExtension(
            in: folder, name: "Headphones", id: "com.apple.HeadphoneSettings",
            displayName: "HeadphoneSettingsExtension", settings: openable
        )
        _ = try Self.makeExtension(
            in: folder, name: "Other", id: "com.apple.other", displayName: "Other", settings: openable,
            point: "com.apple.extensionkit.app-extension-settings"
        )
        let passwords = try Self.makeExtension(
            in: elsewhere, name: "Passwords", id: "com.apple.Passwords-Settings.extension", displayName: "Passwords",
            settings: openable
        )
        let list = ["AppExtensions": [passwords.path: [String: Any]()]]
        try PropertyListSerialization.data(fromPropertyList: list, format: .xml, options: 0)
            .write(to: folder.appendingPathComponent("Passwords.appexlist"))

        let panes = SystemSettingsCatalog.panes(in: folder).sorted { $0.title < $1.title }

        #expect(panes.map(\.title) == ["Battery", "Energy", "Login Items", "Passwords", "Wi\u{2011}Fi"])
        let loginItems = panes.first { $0.title == "Login Items" }
        #expect(loginItems?.url.absoluteString == "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")
        #expect(loginItems?.keywords == ["Login Items & Extensions"])
        #expect(panes.first { $0.title == "Wi\u{2011}Fi" }?.keywords == ["Wi-Fi"])
        #expect(Set(panes.filter { $0.title == "Battery" || $0.title == "Energy" }.map(\.id)).count == 1)
    }
}
