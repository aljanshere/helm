import Foundation
import GRDB

extension ClipboardRepository {
    public static let editableKinds: Set<ClipboardKind> = [.text, .link, .email, .color]

    /// Edit replaces an entry's text in place: it keeps its source, times, count, and pin, takes the kind and title
    /// the new text gets, and stores it as plain text only. An entry that already holds the new text merges into it:
    /// the edited entry takes its pin, its copies, and the widest span of copy times. Returns nil when the entry is
    /// gone or holds no text.
    @discardableResult
    public func update(_ id: String, text: String) throws -> ClipboardEntry? {
        let kind = ClipboardClassifier.textKind(text)
        let data = Data(text.utf8)
        let hash = ClipboardClassifier.hash(kind: kind, data)
        return try writer.write { db in
            guard let old = try Row.fetchOne(
                db, sql: "SELECT rowid, kind, text FROM clipboard_entries WHERE id = ?", arguments: [id]
            ), let oldKind = ClipboardKind(rawValue: old["kind"]), Self.editableKinds.contains(oldKind) else {
                return nil
            }
            let rowid: Int64 = old["rowid"]
            try Self.absorbDuplicates(db, into: id, hash: hash)
            // The index has no update trigger, so the old text leaves it and the new text joins it here.
            try db.execute(
                sql: "INSERT INTO clipboard_fts(clipboard_fts, rowid, text) VALUES ('delete', ?, ?)",
                arguments: [rowid, old["text"] as String?]
            )
            try db.execute(
                sql: "UPDATE clipboard_entries SET kind = ?, title = ?, text = ?, content_hash = ? WHERE id = ?",
                arguments: [kind.rawValue, ClipboardClassifier.firstLine(of: text), text, hash, id]
            )
            try db.execute(sql: "INSERT INTO clipboard_fts(rowid, text) VALUES (?, ?)", arguments: [rowid, text])
            try db.execute(sql: "DELETE FROM clipboard_representations WHERE entry_id = ?", arguments: [id])
            try db.execute(
                sql: "INSERT INTO clipboard_representations (entry_id, uti, data) VALUES (?, ?, ?)",
                arguments: [id, ClipboardType.plainText, data]
            )
            return try Row.fetchOne(db, sql: "\(Self.columns) WHERE id = ?", arguments: [id]).map(Self.entry)
        }
    }

    /// Email entries. SQLite cannot change a CHECK, so the table is copied into a new one with the same rowids, which
    /// the search index points at. Text the classifier now reads as an email becomes one in place, with the hash a new
    /// copy of it gets. Runs once, as `clipboard_v2`.
    static func allowEmails(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE clipboard_entries_v2 (
                id TEXT NOT NULL PRIMARY KEY,
                kind TEXT NOT NULL CHECK (kind IN ('text', 'link', 'email', 'color', 'image', 'file')),
                title TEXT,
                source_bundle_id TEXT,
                content_hash TEXT NOT NULL UNIQUE,
                first_copied_at TEXT NOT NULL,
                last_copied_at TEXT NOT NULL,
                copy_count INTEGER NOT NULL DEFAULT 1,
                pinned_position REAL,
                text TEXT
            ) STRICT;
            INSERT INTO clipboard_entries_v2 (rowid, id, kind, title, source_bundle_id, content_hash, first_copied_at,
                last_copied_at, copy_count, pinned_position, text)
            SELECT rowid, id, kind, title, source_bundle_id, content_hash, first_copied_at, last_copied_at, copy_count,
                pinned_position, text FROM clipboard_entries;
            DROP TABLE clipboard_entries;
            ALTER TABLE clipboard_entries_v2 RENAME TO clipboard_entries;
            CREATE INDEX clipboard_entries_last_copied_at ON clipboard_entries(last_copied_at);
            CREATE TRIGGER clipboard_entries_insert AFTER INSERT ON clipboard_entries BEGIN
                INSERT INTO clipboard_fts(rowid, text) VALUES (new.rowid, new.text);
            END;
            CREATE TRIGGER clipboard_entries_delete AFTER DELETE ON clipboard_entries BEGIN
                INSERT INTO clipboard_fts(clipboard_fts, rowid, text) VALUES ('delete', old.rowid, old.text);
            END;
            """)
        let candidates = try Row.fetchAll(
            db, sql: "SELECT id, text FROM clipboard_entries WHERE kind = 'text' AND instr(text, '@') > 0"
        )
        for row in candidates {
            let text: String = row["text"]
            guard ClipboardClassifier.textKind(text) == .email else { continue }
            let id: String = row["id"]
            let hash = ClipboardClassifier.hash(kind: .email, Data(text.utf8))
            // Two old rows can hold the same address under different hashes, one copied with a byte order mark.
            try absorbDuplicates(db, into: id, hash: hash)
            try db.execute(
                sql: "UPDATE clipboard_entries SET kind = 'email', content_hash = ? WHERE id = ?", arguments: [hash, id]
            )
        }
    }

    /// The entries that hold `hash` merge into entry `id` and go: it takes their pin, their copies, and the widest
    /// span of copy times, so `id` can take that hash.
    private static func absorbDuplicates(_ db: Database, into id: String, hash: String) throws {
        try db.execute(
            sql: """
                UPDATE clipboard_entries SET (pinned_position, copy_count, first_copied_at, last_copied_at) = (
                    SELECT MAX(pinned_position), SUM(copy_count), MIN(first_copied_at), MAX(last_copied_at)
                    FROM clipboard_entries WHERE id = ?1 OR content_hash = ?2
                ) WHERE id = ?1
                """,
            arguments: [id, hash]
        )
        // A migration runs with foreign keys off, so the cascade does not remove the duplicates' representations.
        try db.execute(
            sql: """
                DELETE FROM clipboard_representations WHERE entry_id IN
                    (SELECT id FROM clipboard_entries WHERE content_hash = ? AND id != ?)
                """,
            arguments: [hash, id]
        )
        try db.execute(sql: "DELETE FROM clipboard_entries WHERE content_hash = ? AND id != ?", arguments: [hash, id])
    }
}
