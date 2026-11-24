import CoreGraphics
import GRDB
import Testing
@testable import HelmCore

@MainActor
struct SettingKeyTests {
    private let database: DatabaseQueue

    init() throws {
        database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
    }

    @Test func everyKeyReadsItsDefaultWhenUnset() throws {
        let store = try SettingsStore(database)
        #expect(store.value(.launcherHotkey) == KeyCombo("opt+space"))
        #expect(store.value(.showMenuBarIcon) == true)
        #expect(store.value(.popToRootTimeout) == 90)
        #expect(store.value(.windowMode) == .default)
        #expect(store.value(.showFavoritesInCompactMode) == true)
        #expect(store.value(.aiChatLayout) == AIChatLayout(showsSidebar: false, showsChatSettings: false))
        #expect(store.value(.fileKindFilter) == nil)
    }

    @Test func eachTypeRoundTripsThroughANewStore() throws {
        let store = try SettingsStore(database)
        try store.set(KeyCombo("ctrl+opt+cmd+f18"), for: .launcherHotkey)
        try store.set(false, for: .showMenuBarIcon)
        try store.set(5, for: .popToRootTimeout)
        try store.set(.compact, for: .windowMode)
        try store.set(["display-a": CGPoint(x: 12, y: 40.5)], for: .panelPositions)
        try store.set(AIChatLayout(showsSidebar: false, showsChatSettings: true), for: .aiChatLayout)
        try store.set(.archive, for: .fileKindFilter)

        let reopened = try SettingsStore(database)
        #expect(reopened.value(.launcherHotkey) == KeyCombo("ctrl+opt+cmd+f18"))
        #expect(reopened.value(.showMenuBarIcon) == false)
        #expect(reopened.value(.popToRootTimeout) == 5)
        #expect(reopened.value(.windowMode) == .compact)
        #expect(reopened.value(.panelPositions) == ["display-a": CGPoint(x: 12, y: 40.5)])
        #expect(reopened.value(.aiChatLayout) == AIChatLayout(showsSidebar: false, showsChatSettings: true))
        #expect(reopened.value(.fileKindFilter) == .archive)
    }

    @Test func aClearedHotkeyStaysClearedRatherThanTheDefault() throws {
        try SettingsStore(database).set(nil, for: .launcherHotkey)
        #expect(try SettingsStore(database).value(.launcherHotkey) == .some(nil))
    }

    @Test func theEnvironmentHotkeyOverridesTheStoredOneWithoutSavingIt() throws {
        let store = try SettingsStore(database)
        try store.set(KeyCombo("ctrl+opt+cmd+f18"), for: .launcherHotkey)
        let environment = ["HELM_LAUNCHER_HOTKEY": "ctrl+opt+cmd+f19"]
        #expect(try store.launcherHotkey(environment: environment) == KeyCombo("ctrl+opt+cmd+f19"))
        #expect(try SettingsStore(database).value(.launcherHotkey) == KeyCombo("ctrl+opt+cmd+f18"))
        #expect(try store.launcherHotkey(environment: [:]) == KeyCombo("ctrl+opt+cmd+f18"))
        #expect(throws: SettingsStore.InvalidHotkey.self) {
            try store.launcherHotkey(environment: ["HELM_LAUNCHER_HOTKEY": "cmd+nope"])
        }
    }

    @Test func theSettingsTableIsStrictWithoutRowid() throws {
        let row = try #require(try database.read { db in
            try Row.fetchOne(db, sql: "SELECT wr, strict FROM pragma_table_list WHERE name = 'settings'")
        })
        #expect(row["wr"] as Int == 1)
        #expect(row["strict"] as Int == 1)
    }

    @Test(arguments: [
        ("launcher_hotkey", "cmd+nope"), ("show_menu_bar_icon", "maybe"), ("pop_to_root_timeout", "7"),
        ("panel_positions", "[1, 2]")
    ])
    func aCorruptValueReadsAsTheDefault(_ key: String, _ value: String) throws {
        try database.write { db in
            try db.execute(sql: "INSERT INTO settings (key, value) VALUES (?, ?)", arguments: [key, value])
        }
        let store = try SettingsStore(database)
        #expect(store.value(.launcherHotkey) == KeyCombo("opt+space"))
        #expect(store.value(.showMenuBarIcon) == true)
        #expect(store.value(.popToRootTimeout) == 90)
        #expect(store.value(.panelPositions).isEmpty)
    }

    @Test func theThemeStartsAsClearGlassFollowingMacOS() throws {
        let store = try SettingsStore(database)
        #expect(store.value(.themeGlass) == .clear)
        #expect(store.value(.themeAppearance) == .system)
        #expect(store.value(.themeAccent) == .system)
    }

    @Test func eachThemeChoiceRoundTripsThroughANewStore() throws {
        let store = try SettingsStore(database)
        try store.set(.dark, for: .themeGlass)
        try store.set(.light, for: .themeAppearance)
        try store.set(.graphite, for: .themeAccent)

        let reopened = try SettingsStore(database)
        #expect(reopened.value(.themeGlass) == .dark)
        #expect(reopened.value(.themeAppearance) == .light)
        #expect(reopened.value(.themeAccent) == .graphite)
    }

    @Test(arguments: [("theme_glass", "frosted"), ("theme_appearance", "Dark"), ("theme_accent", "")])
    func anUnknownThemeChoiceReadsAsTheDefault(_ key: String, _ value: String) throws {
        try database.write { db in
            try db.execute(sql: "INSERT INTO settings (key, value) VALUES (?, ?)", arguments: [key, value])
        }
        let store = try SettingsStore(database)
        #expect(store.value(.themeGlass) == .clear)
        #expect(store.value(.themeAppearance) == .system)
        #expect(store.value(.themeAccent) == .system)
    }
}
