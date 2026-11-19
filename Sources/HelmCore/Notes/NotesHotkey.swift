import GRDB

public enum NotesHotkey {
    public static let toggleNotes = CommandID("helm.toggle-notes")

    /// Toggle Notes hides the notes window only while it has the keyboard. A window left on screen while the user
    /// works in another app comes back to the keyboard instead, so it never disappears on the first press.
    public static func togglesToHide(isVisible: Bool, isFocused: Bool) -> Bool {
        isVisible && isFocused
    }

    /// ⌥N becomes Toggle Notes' hotkey. An item that already holds ⌥N keeps it.
    static func seed(_ db: Database) throws {
        try db.execute(
            sql: "INSERT OR IGNORE INTO item_preferences (item_id, hotkey) VALUES (?, 'opt+n')",
            arguments: ["cmd:\(toggleNotes.raw)"]
        )
    }
}
