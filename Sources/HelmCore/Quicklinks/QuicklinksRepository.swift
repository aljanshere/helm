import Foundation
import GRDB

/// The `quicklinks` table, read once at launch and written through on every change.
@MainActor
public final class QuicklinksRepository {
    private let writer: any DatabaseWriter
    public private(set) var all: [Quicklink]

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        let rows = try writer.read { db in try Row.fetchAll(db, sql: "SELECT * FROM quicklinks ORDER BY created_at") }
        all = rows.map { row in
            Quicklink(id: QuicklinkID(row["id"]), name: row["name"], link: row["link"], openWith: row["open_with"])
        }
    }

    nonisolated static func createTable(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE quicklinks (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                link TEXT NOT NULL,
                open_with TEXT,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            ) STRICT, WITHOUT ROWID
            """)
    }

    public subscript(id: QuicklinkID) -> Quicklink? {
        all.first { $0.id == id }
    }

    @discardableResult
    public func insert(name: String, link: String, openWith: String?, at now: Date = Date()) throws -> Quicklink {
        let quicklink = Quicklink(id: .make(at: now), name: name, link: link, openWith: openWith)
        try writer.write { db in
            try db.execute(
                sql: """
                    INSERT INTO quicklinks (id, name, link, open_with, created_at, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                arguments: [quicklink.id.raw, name, link, openWith, now, now]
            )
        }
        all.append(quicklink)
        return quicklink
    }

    public func update(_ quicklink: Quicklink, at now: Date = Date()) throws {
        guard let index = all.firstIndex(where: { $0.id == quicklink.id }) else { return }
        try writer.write { db in
            try db.execute(
                sql: "UPDATE quicklinks SET name = ?, link = ?, open_with = ?, updated_at = ? WHERE id = ?",
                arguments: [quicklink.name, quicklink.link, quicklink.openWith, now, quicklink.id.raw]
            )
        }
        all[index] = quicklink
    }

    public func duplicate(_ id: QuicklinkID, at now: Date = Date()) throws -> Quicklink? {
        guard let original = self[id] else { return nil }
        return try insert(name: "\(original.name) Copy", link: original.link, openWith: original.openWith, at: now)
    }

    public func delete(_ id: QuicklinkID) throws {
        try writer.write { db in
            try db.execute(sql: "DELETE FROM quicklinks WHERE id = ?", arguments: [id.raw])
        }
        all.removeAll { $0.id == id }
    }
}
