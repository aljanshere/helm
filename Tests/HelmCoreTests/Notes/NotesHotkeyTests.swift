import GRDB
import Testing
@testable import HelmCore

@MainActor
struct NotesHotkeyTests {
    private let toggleNotes = ItemID("cmd:helm.toggle-notes")

    @Test func toggleNotesStartsWithOptionN() throws {
        let database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
        #expect(try PreferencesRepository(database)[toggleNotes].hotkey == KeyCombo("opt+n"))
    }

    @Test(arguments: [(false, false, false), (false, true, false), (true, false, false), (true, true, true)])
    func toggleHidesOnlyAFocusedWindow(isVisible: Bool, isFocused: Bool, hides: Bool) {
        // Visible but unfocused: the user clicked another app, so ⌥N brings the window back instead of hiding it.
        #expect(NotesHotkey.togglesToHide(isVisible: isVisible, isFocused: isFocused) == hides)
    }

    @Test func anItemHoldingOptionNKeepsIt() throws {
        let database = try DatabaseQueue()
        try Migrations.migrator.migrate(database, upTo: "currency_v1")
        let chess = ItemID("app:com.apple.Chess")
        try PreferencesRepository(database).save([ItemPreferences(item: chess, hotkey: KeyCombo("opt+n"))])

        try Migrations.migrator.migrate(database)

        let preferences = try PreferencesRepository(database)
        #expect(preferences[chess].hotkey == KeyCombo("opt+n"))
        #expect(preferences[toggleNotes].hotkey == nil)
    }
}
