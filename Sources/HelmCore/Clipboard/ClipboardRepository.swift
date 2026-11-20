import Foundation
import GRDB
import os

/// The `clipboard_entries` and `clipboard_representations` tables, with images as PNG files in `imagesDirectory`.
/// It holds no state, so the watcher writes from a background task while the screen reads on the main thread.
public final class ClipboardRepository: Sendable {
    public static let previewLength = 5000
    private static let log = Logger(subsystem: "com.aljan.helm", category: "clipboard")
    private let writer: any DatabaseWriter
    public let imagesDirectory: URL

    public init(_ writer: any DatabaseWriter, imagesDirectory: URL) {
        self.writer = writer
        self.imagesDirectory = imagesDirectory
    }

    /// `text` and `data` come last, and representations keep a rowid, so a filter or a key lookup never reads
    /// through a large copy's overflow pages. A WITHOUT ROWID table compares whole records while it seeks.
    static func createTables(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE clipboard_entries (
                id TEXT NOT NULL PRIMARY KEY,
                kind TEXT NOT NULL CHECK (kind IN ('text', 'link', 'color', 'image', 'file')),
                title TEXT,
                source_bundle_id TEXT,
                content_hash TEXT NOT NULL UNIQUE,
                first_copied_at TEXT NOT NULL,
                last_copied_at TEXT NOT NULL,
                copy_count INTEGER NOT NULL DEFAULT 1,
                pinned_position REAL,
                text TEXT
            ) STRICT;
            CREATE INDEX clipboard_entries_last_copied_at ON clipboard_entries(last_copied_at);
            CREATE TABLE clipboard_representations (
                entry_id TEXT NOT NULL REFERENCES clipboard_entries(id) ON DELETE CASCADE,
                uti TEXT NOT NULL,
                file_name TEXT,
                data BLOB,
                PRIMARY KEY (entry_id, uti)
            ) STRICT;
            CREATE VIRTUAL TABLE clipboard_fts USING fts5(text, content='clipboard_entries', content_rowid='rowid');
            INSERT INTO clipboard_fts(clipboard_fts, rank) VALUES ('secure-delete', 1);
            CREATE TRIGGER clipboard_entries_insert AFTER INSERT ON clipboard_entries BEGIN
                INSERT INTO clipboard_fts(rowid, text) VALUES (new.rowid, new.text);
            END;
            CREATE TRIGGER clipboard_entries_delete AFTER DELETE ON clipboard_entries BEGIN
                INSERT INTO clipboard_fts(clipboard_fts, rowid, text) VALUES ('delete', old.rowid, old.text);
            END;
            """)
    }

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

    /// A copy whose hash is stored already moves that entry to the top and counts the copy.
    @discardableResult
    public func save(_ candidate: ClipboardCandidate, at now: Date = Date()) throws -> ClipboardEntry {
        try writer.write { db in
            try db.execute(
                sql: """
                    UPDATE clipboard_entries SET last_copied_at = ?, copy_count = copy_count + 1
                    WHERE content_hash = ?
                    """,
                arguments: [now, candidate.contentHash]
            )
            if db.changesCount == 0 { try insert(candidate, at: now, in: db) }
            guard let row = try Row.fetchOne(
                db, sql: "\(Self.columns) WHERE content_hash = ?", arguments: [candidate.contentHash]
            ) else { throw DatabaseError(message: "clipboard entry vanished after save") }
            return Self.entry(row)
        }
    }

    private func insert(_ candidate: ClipboardCandidate, at now: Date, in db: Database) throws {
        let id = ulid(at: now)
        try db.execute(
            sql: """
                INSERT INTO clipboard_entries
                    (id, kind, title, text, source_bundle_id, content_hash, first_copied_at, last_copied_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
            arguments: [
                id, candidate.kind.rawValue, candidate.title, candidate.text, candidate.sourceBundleID,
                candidate.contentHash, now, now
            ]
        )
        for representation in candidate.representations {
            var data: Data? = representation.data
            var fileName: String?
            if representation.uti == ClipboardType.png {
                fileName = "\(candidate.contentHash).png"
                try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
                try representation.data.write(to: imagesDirectory.appending(path: fileName ?? ""), options: .atomic)
                data = nil
            }
            try db.execute(
                sql: "INSERT INTO clipboard_representations (entry_id, uti, data, file_name) VALUES (?, ?, ?, ?)",
                arguments: [id, representation.uti, data, fileName]
            )
        }
    }

    /// A file entry's text is its paths, one per line and short, so the list reads it for the first file's icon.
    private static let columns = """
        SELECT id, kind, title, source_bundle_id, content_hash, first_copied_at, last_copied_at, copy_count,
            pinned_position, CASE kind WHEN 'file' THEN substr(text, 1, 1024) END AS paths FROM clipboard_entries
        """

    private static func entry(_ row: Row) -> ClipboardEntry {
        let paths: String? = row["paths"]
        return ClipboardEntry(
            id: row["id"], kind: ClipboardKind(rawValue: row["kind"]) ?? .text, title: row["title"] ?? "",
            sourceBundleID: row["source_bundle_id"], contentHash: row["content_hash"],
            firstCopiedAt: row["first_copied_at"], lastCopiedAt: row["last_copied_at"], copyCount: row["copy_count"],
            isPinned: row["pinned_position"] as Double? != nil,
            filePath: paths?.split(separator: "\n").first.map(String.init)
        )
    }

    /// An image entry's PNG, named by its hash when it was saved.
    public func imageFile(of entry: ClipboardEntry) -> URL? {
        entry.kind == .image ? imagesDirectory.appending(path: "\(entry.contentHash).png") : nil
    }

    /// Pinned entries first, the latest pin on top, then the most recently copied. A query matches word prefixes
    /// of the text in any order.
    public func entries(matching query: String = "", kind: ClipboardKind? = nil) throws -> [ClipboardEntry] {
        var conditions: [String] = []
        var arguments: StatementArguments = []
        if let match = Self.ftsQuery(query) {
            conditions.append("rowid IN (SELECT rowid FROM clipboard_fts WHERE clipboard_fts MATCH ?)")
            arguments += [match]
        }
        if let kind {
            conditions.append("kind = ?")
            arguments += [kind.rawValue]
        }
        let filter = conditions.isEmpty ? "" : " WHERE " + conditions.joined(separator: " AND ")
        let order = " ORDER BY pinned_position DESC NULLS LAST, last_copied_at DESC"
        return try writer.read { db in
            try Row.fetchAll(db, sql: Self.columns + filter + order, arguments: arguments).map(Self.entry)
        }
    }

    /// Each word becomes a quoted prefix term, so punctuation in the query never reads as FTS5 syntax.
    static func ftsQuery(_ query: String) -> String? {
        let terms = query.split(whereSeparator: \.isWhitespace).map { word in
            "\"\(word.replacingOccurrences(of: "\"", with: "\"\""))\"*"
        }
        return terms.isEmpty ? nil : terms.joined(separator: " ")
    }

    public func detail(of id: String) throws -> ClipboardDetail? {
        try writer.read { db in
            guard let row = try Row.fetchOne(
                db, sql: "SELECT text FROM clipboard_entries WHERE id = ?", arguments: [id]
            ) else { return nil }
            let text: String? = row["text"]
            let representations = try Row.fetchAll(
                db, sql: "SELECT uti, file_name FROM clipboard_representations WHERE entry_id = ? ORDER BY uti",
                arguments: [id]
            )
            let image = representations.lazy.compactMap { $0["file_name"] as String? }.first
            return ClipboardDetail(
                preview: text.map { String($0.prefix(Self.previewLength)) }, characterCount: text?.count,
                wordCount: text?.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count,
                imageFile: image.map { imagesDirectory.appending(path: $0) },
                types: representations.map { $0["uti"] }
            )
        }
    }

    /// What Paste and Copy write back, with an image read from its file.
    public func representations(of id: String) throws -> [ClipboardRepresentation] {
        let rows = try writer.read { db in
            try Row.fetchAll(
                db, sql: "SELECT uti, data, file_name FROM clipboard_representations WHERE entry_id = ?",
                arguments: [id]
            )
        }
        return try rows.map { row in
            guard let fileName: String = row["file_name"] else {
                return ClipboardRepresentation(uti: row["uti"], data: row["data"] ?? Data())
            }
            return ClipboardRepresentation(
                uti: row["uti"], data: try Data(contentsOf: imagesDirectory.appending(path: fileName))
            )
        }
    }

    public func plainText(of id: String) throws -> String? {
        try writer.read { db in
            try String.fetchOne(db, sql: "SELECT text FROM clipboard_entries WHERE id = ?", arguments: [id])
        }
    }

    /// Paste moves the entry to the top.
    public func touch(_ id: String, at now: Date = Date()) throws {
        try writer.write { db in
            try db.execute(sql: "UPDATE clipboard_entries SET last_copied_at = ? WHERE id = ?", arguments: [now, id])
        }
    }

    /// Returns whether the entry is pinned now.
    @discardableResult
    public func togglePin(_ id: String) throws -> Bool {
        try writer.write { db in
            try db.execute(
                sql: """
                    UPDATE clipboard_entries SET pinned_position = CASE WHEN pinned_position IS NULL
                        THEN (SELECT COALESCE(MAX(pinned_position), 0) + 1 FROM clipboard_entries) END
                    WHERE id = ?
                    """,
                arguments: [id]
            )
            return try Double.fetchOne(
                db, sql: "SELECT pinned_position FROM clipboard_entries WHERE id = ?", arguments: [id]
            ) != nil
        }
    }

    public func delete(_ id: String) throws {
        _ = try delete(where: "id = ?", arguments: [id])
    }

    /// Delete All keeps pinned entries.
    @discardableResult
    public func deleteAllUnpinned() throws -> Int {
        try delete(where: "pinned_position IS NULL", arguments: [])
    }

    @discardableResult
    public func deleteUnpinned(lastCopiedBefore cutoff: Date) throws -> Int {
        try delete(where: "pinned_position IS NULL AND last_copied_at < ?", arguments: [cutoff])
    }

    /// Representations go with their entry by cascade; image files go once the rows are gone. The whole delete holds
    /// the writer, so `waitForWrites` never returns between the rows and the files.
    private func delete(where condition: String, arguments: StatementArguments) throws -> Int {
        try writer.writeWithoutTransaction { db in
            var count = 0
            var files: [String] = []
            try db.inTransaction {
                files = try String.fetchAll(
                    db,
                    sql: """
                        SELECT file_name FROM clipboard_representations WHERE file_name IS NOT NULL
                        AND entry_id IN (SELECT id FROM clipboard_entries WHERE \(condition))
                        """,
                    arguments: arguments
                )
                try db.execute(sql: "DELETE FROM clipboard_entries WHERE \(condition)", arguments: arguments)
                count = db.changesCount
                return .commit
            }
            for file in files { try? FileManager.default.removeItem(at: imagesDirectory.appending(path: file)) }
            Self.checkpoint(db)
            return count
        }
    }

    /// A kill between a delete's commit and its file removal leaves an image no entry names, and a reader that
    /// outlasted the busy timeout leaves deleted text in the WAL. Launch removes both. Returns the images removed.
    @discardableResult
    public func removeLeftovers() throws -> Int {
        try writer.writeWithoutTransaction { db in
            let named = Set(try String.fetchAll(
                db, sql: "SELECT file_name FROM clipboard_representations WHERE file_name IS NOT NULL"
            ))
            let files: [String]
            do {
                files = try FileManager.default.contentsOfDirectory(atPath: imagesDirectory.path)
            } catch CocoaError.fileReadNoSuchFile {
                files = []
            }
            let orphans = files.filter { !named.contains($0) }
            for file in orphans { try FileManager.default.removeItem(at: imagesDirectory.appending(path: file)) }
            Self.checkpoint(db)
            return orphans.count
        }
    }

    /// Returns once every write queued before it is done.
    public func waitForWrites() throws {
        try writer.writeWithoutTransaction { _ in }
    }

    /// secure_delete zeroes the freed pages; TRUNCATE also drops the WAL frames that still hold the text.
    /// The entries are gone either way, so a reader that outlasts the busy timeout is logged, not reported
    /// as a failed delete; the next delete's checkpoint, or the next launch, erases the frames.
    private static func checkpoint(_ db: Database) {
        do {
            _ = try db.checkpoint(.truncate)
        } catch {
            log.error("clipboard.checkpoint failed: \(error, privacy: .public)")
        }
    }
}
