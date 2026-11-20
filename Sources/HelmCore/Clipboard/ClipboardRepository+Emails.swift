import GRDB

extension ClipboardRepository {
    /// Email entries. SQLite cannot change a CHECK, so the table is copied into a new one with the same rowids, which
    /// the search index points at. Runs once, as `clipboard_v2`.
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
    }
}
