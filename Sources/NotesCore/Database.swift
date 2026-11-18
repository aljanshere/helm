import Foundation
import GRDB

public enum Database {
    public static func defaultURL(in dataDirectory: URL) -> URL {
        dataDirectory.appending(path: "notes.sqlite")
    }

    public static func open(at url: URL) throws -> DatabaseQueue {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        var config = Configuration()
        config.journalMode = .wal
        return try migrate(DatabaseQueue(path: url.path, configuration: config))
    }

    public static func inMemory() throws -> DatabaseQueue {
        try migrate(DatabaseQueue())
    }

    // foreign_keys=ON is GRDB's default (`Configuration.foreignKeysEnabled`).
    private static func migrate(_ queue: DatabaseQueue) throws -> DatabaseQueue {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("0001_notes") { conn in try conn.execute(sql: notesSQL) }
        try migrator.migrate(queue)
        return queue
    }

    /// The `notes.sqlite` schema; keep it byte-identical so existing notes databases open unchanged.
    private static let notesSQL = """
        CREATE TABLE notes (
          id TEXT NOT NULL PRIMARY KEY,
          title TEXT,
          text TEXT NOT NULL,
          raw_content TEXT,
          pinned REAL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT,
          last_accessed_at TEXT NOT NULL,
          caret_position INTEGER NOT NULL DEFAULT 0
        ) STRICT, WITHOUT ROWID;
        CREATE INDEX notes_updated_at ON notes(updated_at);
        CREATE INDEX notes_last_accessed_at ON notes(last_accessed_at);
        CREATE INDEX notes_pinned ON notes(pinned);
        CREATE TABLE settings (key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL) STRICT, WITHOUT ROWID;
        """
}
