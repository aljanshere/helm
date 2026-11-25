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

    @Test func theFilesListedBeforeStayUntilTheLastRowsOfASearchLand() {
        var search = RootSearch()
        search.files = ["a/plan.md", "a/planet.png", "a/logo.png"].map { Self.file("/Users/al/\($0)") }
        let found = [Self.file("/Users/al/b/plans")]
        let listsFirst = search.land(found, isLast: false, for: "plan")
        #expect(listsFirst)
        // A file the section did not list goes, so the files do not pile up over many searches.
        #expect(search.files.map(\.name) == ["plans", "plan.md", "planet.png"])
        let again = search.land(found + [Self.file("/Users/al/a/plan.md")], isLast: false, for: "plan")
        #expect(again)
        #expect(search.files.map(\.name) == ["plans", "plan.md", "planet.png"])
        let listsLast = search.land(found, isLast: true, for: "plan")
        #expect(listsLast)
        #expect(search.files.map(\.name) == ["plans"])
    }

    @Test func aSearchListsNothingWhileTheSectionHidesAllItFound() {
        var search = RootSearch()
        search.files = [Self.file("/Users/al/a/plan.md")]
        let hidden = [Self.file("/Users/al/web/node_modules/plan/plan.js")]
        let lists = search.land(hidden, isLast: false, for: "plan")
        #expect(!lists)
        #expect(search.files.map(\.name) == ["plan.js", "plan.md"])
    }

    @Test func aQueryShorterThanThreeLettersAsksForNoFiles() {
        #expect(RootSearch.fileTerm(for: " lo ") == nil)
        #expect(RootSearch.fileTerm(for: " log ") == "log")
        #expect(!sections("lo", files: [Self.file("/Users/al/lo.txt")]).contains { $0.kind == .files })
    }

    @Test func aTypedPathAsksForNoFiles() {
        #expect(RootSearch.fileTerm(for: " /usr/bin") == nil)
        #expect(RootSearch.fileTerm(for: "~/Documents") == nil)
        #expect(RootSearch.fileTerm(for: "usr/bin") == "usr/bin")
    }

    @Test func aPartialPathListsTheNameInThatFolder() {
        let found = [
            Self.file("/Users/al/proj/out/preview-s01-s07.mp4"), Self.file("/Users/al/other/preview-s01-s07.mp4"),
            Self.file("/Users/al/proj/checkout/preview-s01-s07.mp4")
        ]
        let rows = { (query: String) in
            self.sections(query, files: found).first { $0.kind == .files }?.rows.map(\.subtitle)
        }
        #expect(rows("out/preview-s01-s07.mp4") == ["~/proj/out"])
        #expect(rows("OUT/prev") == ["~/proj/out"])
        #expect(rows("proj/out/prev") == ["~/proj/out"])
        #expect(rows("al/other/preview") == ["~/other"])
    }

    @Test func aPartialPathCountsOnlyTheNameTowardTheThreeLetters() {
        #expect(RootSearch.fileTerm(for: "out/pr") == nil)
        #expect(RootSearch.fileTerm(for: "out/") == nil)
        #expect(RootSearch.fileTerm(for: "1/2") == nil)
        #expect(RootSearch.fileTerm(for: "out/pre") == "out/pre")
    }

    @Test func appsAndPackageFilesStayOutOfFiles() {
        let found = [
            Self.file("/Users/al/x/LoginHelper.app"), Self.file("/Users/al/web/node_modules/login-pkg"),
            Self.file("/Users/al/web/login.ts")
        ]
        #expect(sections("login", files: found).first { $0.kind == .files }?.rows.map(\.title) == ["login.ts"])
    }

    @Test func libraryFilesStayOutOfFiles() {
        let found = [
            Self.file("/Users/al/Library/Caches/login.db"), Self.file("/Users/al/Library/login.plist"),
            Self.file("/Users/al/LibraryNotes/login.md")
        ]
        #expect(sections("login", files: found).first { $0.kind == .files }?.rows.map(\.title) == ["login.md"])
    }

    @Test func iCloudDriveFilesShowInFiles() {
        let drive = "/Users/al/Library/Mobile Documents/com~apple~CloudDocs"
        let found = [Self.file(drive + "/Documents/login.pdf"), Self.file(drive + "/login-notes.txt")]
        #expect(sections("login", files: found).first { $0.kind == .files }?.rows.map(\.title)
            == ["login.pdf", "login-notes.txt"])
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

    private static func openable(_ extra: [String: Any] = [:]) -> [String: Any] {
        extra.merging(["allowsXAppleSystemPreferencesURLScheme": true]) { $1 }
    }

    private static func writeFixtures(in folder: URL) throws {
        let pages: [String: (id: String, settings: [String: Any])] = [
            "Login Items": (
                "com.apple.LoginItems-Settings.extension", openable(["alt_name": "Login Items & Extensions"])
            ),
            "Wi\u{2011}Fi": ("com.apple.wifi-settings-extension", openable()),
            "PowerPreferences": (
                "com.apple.Battery-Settings.extension",
                openable(["representations": [["sidebar-name": "Energy"], ["sidebar-name": "Battery"]]])
            ),
            "Apple Account": (
                "com.apple.systempreferences.AppleIDSettings", openable(["scenes": ["icloud": ["label": "iCloud"]]])
            ),
            "Game Controllers": (
                "com.apple.Game-Controller-Settings.extension",
                openable(["representations": [["values_from_preferences": [["key": "show"]]]]])
            ),
            "Home": ("com.apple.Home.PrivacySettingsExtension", [:]),
            "HeadphoneSettingsExtension": ("com.apple.HeadphoneSettings", openable())
        ]
        for (title, page) in pages {
            _ = try makeExtension(in: folder, name: page.id, id: page.id, displayName: title, settings: page.settings)
        }
        _ = try makeExtension(
            in: folder, name: "Other", id: "com.apple.other", displayName: "Other", settings: openable(),
            point: "com.apple.extensionkit.app-extension-settings"
        )
    }

    @Test func listsEveryOpenableSettingsExtensionByItsSidebarNames() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let elsewhere = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: elsewhere)
        }
        try Self.writeFixtures(in: folder)
        let passwords = try Self.makeExtension(
            in: elsewhere, name: "Passwords", id: "com.apple.Passwords-Settings.extension", displayName: "Passwords",
            settings: Self.openable()
        )
        let list = ["AppExtensions": [passwords.path: [String: Any]()]]
        try PropertyListSerialization.data(fromPropertyList: list, format: .xml, options: 0)
            .write(to: folder.appendingPathComponent("Passwords.appexlist"))

        let panes = SystemSettingsCatalog.panes(in: folder).sorted { $0.title < $1.title }

        #expect(panes.map(\.title) == [
            "Apple Account", "Battery", "Energy", "Login Items", "Passwords", "Wi\u{2011}Fi", "iCloud"
        ])
        #expect(panes.first { $0.title == "iCloud" }?.id == "com.apple.systempreferences.AppleIDSettings:icloud")
        let loginItems = panes.first { $0.title == "Login Items" }
        #expect(loginItems?.url.absoluteString == "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")
        #expect(loginItems?.keywords == ["Login Items & Extensions"])
        #expect(panes.first { $0.title == "Wi\u{2011}Fi" }?.keywords == ["Wi-Fi"])
        let power = panes.filter { $0.title == "Battery" || $0.title == "Energy" }
        #expect(Set(power.map(\.id)) == ["com.apple.Battery-Settings.extension"])
        #expect(Set(power.map(\.key)) == [
            "com.apple.Battery-Settings.extension#Energy", "com.apple.Battery-Settings.extension#Battery"
        ])
        let loginItemsRow = RootItem(systemSetting: try #require(loginItems))
        #expect(loginItemsRow.id == ItemID("setting:com.apple.LoginItems-Settings.extension"))
    }

    @Test func opensAScenePageThroughItsAnchor() {
        let bundle = URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions/AppleIDSettings.appex")
        let id = "com.apple.systempreferences.AppleIDSettings"
        let iCloud = SystemSettingsPane(id: "\(id):icloud", title: "iCloud", bundle: bundle)
        #expect(iCloud.url.absoluteString == "x-apple.systempreferences:\(id)?iCloud")
    }

    @Test func leavesOutTheSetupReminders() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try Self.makeExtension(
            in: folder, name: "FollowUpSettingsExtension", id: "com.apple.FollowUpSettings.FollowUpSettingsExtension",
            displayName: "FollowUps", settings: Self.openable()
        )
        #expect(SystemSettingsCatalog.panes(in: folder).isEmpty)
    }
}
