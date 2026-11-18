import GRDB

public enum NotesHotkey {
    public static let toggleNotes = CommandID("helm.toggle-notes")

    /// ⌥N becomes Toggle Notes' hotkey. An item that already holds ⌥N keeps it.
    static func seed(_ db: Database) throws {
        try db.execute(
            sql: "INSERT OR IGNORE INTO item_preferences (item_id, hotkey) VALUES (?, 'opt+n')",
            arguments: ["cmd:\(toggleNotes.raw)"]
        )
    }
}
