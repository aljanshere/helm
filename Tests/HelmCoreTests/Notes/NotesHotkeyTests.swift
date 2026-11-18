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

    @Test func anItemHoldingOptionNKeepsIt() throws {
        let database = try DatabaseQueue()
        try Migrations.migrator.migrate(database, upTo: "quicklinks_v2_seed")
        let chess = ItemID("app:com.apple.Chess")
        try PreferencesRepository(database).save([ItemPreferences(item: chess, hotkey: KeyCombo("opt+n"))])

        try Migrations.migrator.migrate(database)

        let preferences = try PreferencesRepository(database)
        #expect(preferences[chess].hotkey == KeyCombo("opt+n"))
        #expect(preferences[toggleNotes].hotkey == nil)
    }
}
