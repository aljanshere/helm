import Foundation
import GRDB

extension Note: FetchableRecord {
    public static var databaseColumnDecodingStrategy: DatabaseColumnDecodingStrategy { .convertFromSnakeCase }
}

private struct ListCursor: Codable {
    let pinned: Double?
    let updatedAt: String
    let id: String
}

private struct BrowseCursor: Codable {
    let rank: Int
    let pinned: Double?
    let lastAccessedAt: String
    let id: String
}

/// `%filter%` with LIKE wildcards escaped for `ESCAPE '\'`; empty filter means no filter.
private func likePattern(_ filter: String?) -> String? {
    guard let filter, !filter.isEmpty else { return nil }
    let escaped = filter
        .replacingOccurrences(of: #"\"#, with: #"\\"#)
        .replacingOccurrences(of: "%", with: #"\%"#)
        .replacingOccurrences(of: "_", with: #"\_"#)
    return "%\(escaped)%"
}

/// Port of the Tauri clone's `db.rs` `NotesRepository`; SQL strings are kept identical.
public struct NotesRepository: Sendable {
    // swiftlint:disable identifier_name
    public let db: DatabaseQueue

    public init(db: DatabaseQueue) {
        self.db = db
    }
    // swiftlint:enable identifier_name

    public func insert(text: String, title: String? = nil, rawContent: String? = nil) throws -> Note {
        let id = ULID.generate()
        let firstLine = text.prefix { !$0.isNewline }.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = title ?? (firstLine.isEmpty ? nil : firstLine)
        return try db.write { conn in
            try conn.execute(
                sql: """
                    INSERT INTO notes (id, title, text, raw_content, created_at, updated_at, last_accessed_at)
                    VALUES (?1, ?2, ?3, ?4, ?5, ?5, ?5) ON CONFLICT(id) DO NOTHING
                    """,
                arguments: [id, title, text, rawContent, NoteDate.now()]
            )
            return try require(conn, id)
        }
    }

    /// Live or deleted.
    public func get(id: String) throws -> Note? {
        try db.read { conn in try fetch(conn, id) }
    }

    public func update(id: String, update: NoteUpdate, expectedUpdatedAt: String?) throws -> Note {
        guard ULID.isValid(id) else { throw NoteError.invalidNoteId }
        return try db.write { conn in
            guard let note = try fetch(conn, id), note.deletedAt == nil else { throw NoteError.noteNotFound }
            if let expectedUpdatedAt, expectedUpdatedAt != note.updatedAt { throw NoteError.updateConflict }
            let contentChanged = update.title != nil || update.text != nil || update.rawContent != nil
            let updatedAt = contentChanged ? NoteDate.step(after: note.updatedAt) : note.updatedAt
            try conn.execute(
                sql: """
                    UPDATE notes SET title = COALESCE(?2, title), text = COALESCE(?3, text),
                      raw_content = COALESCE(?4, raw_content), caret_position = COALESCE(?5, caret_position),
                      updated_at = ?6
                    WHERE id = ?1
                    """,
                arguments: [id, update.title, update.text, update.rawContent, update.caretPosition, updatedAt]
            )
            return try require(conn, id)
        }
    }

    public func delete(id: String) throws {
        try db.write { conn in
            guard let updatedAt = try nextUpdatedAt(conn, "id = ?1 AND deleted_at IS NULL", [id]) else { return }
            try conn.execute(
                sql: """
                    UPDATE notes SET deleted_at = ?2, pinned = NULL, updated_at = ?3
                    WHERE id = ?1 AND deleted_at IS NULL
                    """,
                arguments: [id, NoteDate.now(), updatedAt]
            )
        }
    }

    public func deleteAll() throws {
        try db.write { conn in
            guard let updatedAt = try nextUpdatedAt(conn, "deleted_at IS NULL", []) else { return }
            try conn.execute(
                sql: "UPDATE notes SET deleted_at = ?1, pinned = NULL, updated_at = ?2 WHERE deleted_at IS NULL",
                arguments: [NoteDate.now(), updatedAt]
            )
        }
    }

    public func recover(id: String) throws -> Note {
        try db.write { conn in
            guard let updatedAt = try nextUpdatedAt(conn, "id = ?1 AND deleted_at IS NOT NULL", [id]) else {
                throw NoteError.noteNotFound
            }
            try conn.execute(
                sql: "UPDATE notes SET deleted_at = NULL, updated_at = ?2 WHERE id = ?1 AND deleted_at IS NOT NULL",
                arguments: [id, updatedAt]
            )
            return try require(conn, id)
        }
    }

    public func permanentlyDelete(id: String) throws {
        try db.write { conn in
            try conn.execute(sql: "DELETE FROM notes WHERE id = ?1 AND deleted_at IS NOT NULL", arguments: [id])
        }
    }

    public func emptyTrash() throws {
        try db.write { conn in try conn.execute(sql: "DELETE FROM notes WHERE deleted_at IS NOT NULL") }
    }

    /// Returns the number of purged notes.
    public func purgeOldDeleted(cutoff: String) throws -> Int {
        try db.write { conn in
            try conn.execute(
                sql: "DELETE FROM notes WHERE deleted_at IS NOT NULL AND deleted_at < ?1",
                arguments: [cutoff]
            )
            return conn.changesCount
        }
    }

    public func listDeleted() throws -> [Note] {
        try db.read { conn in
            try Note.fetchAll(
                conn,
                sql: "SELECT * FROM notes WHERE deleted_at IS NOT NULL ORDER BY deleted_at DESC, id ASC"
            )
        }
    }

    public func count() throws -> Int {
        try db.read { conn in try Int.fetchOne(conn, sql: "SELECT COUNT(*) FROM notes WHERE deleted_at IS NULL") ?? 0 }
    }

    public func touchAccessed(id: String) throws {
        try db.write { conn in
            try conn.execute(
                sql: "UPDATE notes SET last_accessed_at = ?2 WHERE id = ?1 AND deleted_at IS NULL",
                arguments: [id, NoteDate.now()]
            )
        }
    }

    /// Live notes, `pinned ASC NULLS LAST, updated_at DESC, id ASC`; keyset cursor treats NULL pinned as +inf.
    public func list(cursor: String?, limit: Int, filter: String?) throws -> Page<Note> {
        let cursor = try cursor.map { try JSONDecoder().decode(ListCursor.self, from: Data($0.utf8)) }
        return try db.read { conn in
            try page(
                conn,
                sql: #"""
                    SELECT * FROM (
                      SELECT *, IFNULL(pinned, 9e999) AS pin_key FROM notes
                      WHERE deleted_at IS NULL
                        AND (?1 IS NULL OR title LIKE ?1 ESCAPE '\' OR text LIKE ?1 ESCAPE '\')
                    )
                    WHERE ?4 IS NULL
                       OR pin_key > IFNULL(?2, 9e999)
                       OR (pin_key = IFNULL(?2, 9e999)
                           AND (updated_at < ?3 OR (updated_at = ?3 AND id > ?4)))
                    ORDER BY pinned ASC NULLS LAST, updated_at DESC, id ASC
                    LIMIT ?5
                    """#,
                arguments: [likePattern(filter), cursor?.pinned, cursor?.updatedAt, cursor?.id, limit + 1],
                limit: limit
            ) { row in
                ListCursor(pinned: row["pinned"], updatedAt: row["updated_at"], id: row["id"])
            }
        }
    }

    /// Live notes; title matches first when filtered, then `pinned ASC NULLS LAST, last_accessed_at DESC, id ASC`.
    public func browse(cursor: String?, limit: Int, filter: String?) throws -> Page<Note> {
        let cursor = try cursor.map { try JSONDecoder().decode(BrowseCursor.self, from: Data($0.utf8)) }
        return try db.read { conn in
            try page(
                conn,
                sql: #"""
                    SELECT * FROM (
                      SELECT *, CASE WHEN title LIKE ?1 ESCAPE '\' THEN 0 ELSE 1 END AS title_rank,
                             IFNULL(pinned, 9e999) AS pin_key
                      FROM notes
                      WHERE deleted_at IS NULL
                        AND (?1 IS NULL OR title LIKE ?1 ESCAPE '\' OR text LIKE ?1 ESCAPE '\')
                    )
                    WHERE ?5 IS NULL
                       OR title_rank > ?2
                       OR (title_rank = ?2
                           AND (pin_key > IFNULL(?3, 9e999)
                                OR (pin_key = IFNULL(?3, 9e999)
                                    AND (last_accessed_at < ?4 OR (last_accessed_at = ?4 AND id > ?5)))))
                    ORDER BY title_rank ASC, pinned ASC NULLS LAST, last_accessed_at DESC, id ASC
                    LIMIT ?6
                    """#,
                arguments: [
                    likePattern(filter), cursor?.rank, cursor?.pinned, cursor?.lastAccessedAt, cursor?.id, limit + 1
                ],
                limit: limit
            ) { row in
                BrowseCursor(
                    rank: row["title_rank"], pinned: row["pinned"],
                    lastAccessedAt: row["last_accessed_at"], id: row["id"]
                )
            }
        }
    }

    public func windowData(noteId: String?) throws -> WindowData {
        try db.read { conn in
            let current = try Note.fetchOne(
                conn, sql: "SELECT * FROM notes WHERE id = ?1 AND deleted_at IS NULL", arguments: [noteId]
            ) ?? Note.fetchOne(
                conn, sql: "SELECT * FROM notes WHERE deleted_at IS NULL ORDER BY updated_at DESC, id ASC LIMIT 1"
            )
            let neighbours = try Row.fetchOne(
                conn,
                sql: """
                    SELECT prev_id, next_id FROM (
                      SELECT id, LAG(id) OVER w AS prev_id, LEAD(id) OVER w AS next_id
                      FROM notes WHERE deleted_at IS NULL
                      WINDOW w AS (ORDER BY updated_at DESC, id ASC)
                    ) WHERE id = ?1
                    """,
                arguments: [current?.id]
            )
            let pinnedShortcutNoteIds = try String.fetchAll(
                conn,
                sql: """
                    SELECT id FROM notes WHERE deleted_at IS NULL AND pinned IS NOT NULL
                    ORDER BY pinned ASC LIMIT 9
                    """
            )
            return WindowData(
                currentNote: current,
                previousNoteId: neighbours?["prev_id"],
                nextNoteId: neighbours?["next_id"],
                pinnedShortcutNoteIds: pinnedShortcutNoteIds
            )
        }
    }

}

// MARK: - Pinning

extension NotesRepository {
    /// Appends to the end of the pinned list.
    public func pin(id: String) throws {
        try db.write { conn in
            let filter = "id = ?1 AND deleted_at IS NULL AND pinned IS NULL"
            guard let updatedAt = try nextUpdatedAt(conn, filter, [id]) else { return }
            try conn.execute(
                sql: """
                    UPDATE notes SET pinned = (SELECT COALESCE(MAX(pinned), 0.0) + 1000.0 FROM notes),
                      updated_at = ?2
                    WHERE id = ?1
                    """,
                arguments: [id, updatedAt]
            )
        }
    }

    public func unpin(id: String) throws {
        try db.write { conn in
            guard let updatedAt = try nextUpdatedAt(conn, "id = ?1 AND pinned IS NOT NULL", [id]) else { return }
            try conn.execute(
                sql: "UPDATE notes SET pinned = NULL, updated_at = ?2 WHERE id = ?1",
                arguments: [id, updatedAt]
            )
        }
    }

    public func movePinnedUp(id: String) throws {
        try swapPinned(
            id: id,
            neighbourSQL: """
                SELECT n.id, n.pinned, c.pinned FROM notes c
                JOIN notes n ON n.deleted_at IS NULL AND n.pinned < c.pinned
                WHERE c.id = ?1 ORDER BY n.pinned DESC LIMIT 1
                """
        )
    }

    public func movePinnedDown(id: String) throws {
        try swapPinned(
            id: id,
            neighbourSQL: """
                SELECT n.id, n.pinned, c.pinned FROM notes c
                JOIN notes n ON n.deleted_at IS NULL AND n.pinned > c.pinned
                WHERE c.id = ?1 ORDER BY n.pinned ASC LIMIT 1
                """
        )
    }

}

// MARK: - Settings

extension NotesRepository {
    public func settingsGet(key: String) throws -> String? {
        try db.read { conn in
            try String.fetchOne(conn, sql: "SELECT value FROM settings WHERE key = ?1", arguments: [key])
        }
    }

    public func settingsSet(key: String, value: String) throws {
        try db.write { conn in
            try conn.execute(
                sql: """
                    INSERT INTO settings (key, value) VALUES (?1, ?2)
                    ON CONFLICT(key) DO UPDATE SET value = excluded.value
                    """,
                arguments: [key, value]
            )
        }
    }
}

private extension NotesRepository {
    func fetch(_ conn: GRDB.Database, _ id: String) throws -> Note? {
        try Note.fetchOne(conn, sql: "SELECT * FROM notes WHERE id = ?1", arguments: [id])
    }

    func require(_ conn: GRDB.Database, _ id: String) throws -> Note {
        guard let note = try fetch(conn, id) else { throw NoteError.noteNotFound }
        return note
    }

    /// `NoteDate.step` of the newest `updated_at` among the matched rows; nil if nothing matches.
    func nextUpdatedAt(_ conn: GRDB.Database, _ filter: String, _ arguments: StatementArguments) throws -> String? {
        try String.fetchOne(conn, sql: "SELECT MAX(updated_at) FROM notes WHERE \(filter)", arguments: arguments)
            .map(NoteDate.step(after:))
    }

    /// `neighbourSQL` yields (neighbour id, neighbour pinned, own pinned); no row means no-op.
    func swapPinned(id: String, neighbourSQL: String) throws {
        try db.write { conn in
            guard let row = try Row.fetchOne(conn, sql: neighbourSQL, arguments: [id]) else { return }
            let other: String = row[0]
            let theirs: Double = row[1]
            let mine: Double = row[2]
            guard let updatedAt = try nextUpdatedAt(conn, "id IN (?1, ?2)", [id, other]) else { return }
            try conn.execute(
                sql: """
                    UPDATE notes SET pinned = CASE id WHEN ?1 THEN ?3 ELSE ?4 END, updated_at = ?5
                    WHERE id IN (?1, ?2)
                    """,
                arguments: [id, other, theirs, mine, updatedAt]
            )
        }
    }

    /// Runs `sql` (bound with LIMIT `limit + 1`) and turns the extra row into `nextCursor`.
    func page<C: Encodable>(
        _ conn: GRDB.Database,
        sql: String,
        arguments: StatementArguments,
        limit: Int,
        cursorOf: (Row) -> C
    ) throws -> Page<Note> {
        let rows = try Row.fetchAll(conn, sql: sql, arguments: arguments)
        let kept = rows.prefix(limit)
        let nextCursor = try rows.count > limit
            ? kept.last.flatMap { String(data: try JSONEncoder().encode(cursorOf($0)), encoding: .utf8) }
            : nil
        return Page(entries: try kept.map(Note.init(row:)), nextCursor: nextCursor)
    }
}
