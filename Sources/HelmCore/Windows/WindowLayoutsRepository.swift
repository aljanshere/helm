import Foundation
import GRDB

/// The `window_layouts` table, one row per layout with its entries as JSON. Read once at launch and written through
/// on every change.
@MainActor
public final class WindowLayoutsRepository {
    private let writer: any DatabaseWriter
    public private(set) var all: [WindowLayout]

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        let rows = try writer.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM window_layouts ORDER BY created_at")
        }
        all = try rows.map { row in
            let entries: String = row["entries"]
            return WindowLayout(
                id: WindowLayoutID(row["id"]), name: row["name"],
                entries: try JSONDecoder().decode([WindowLayout.Entry].self, from: Data(entries.utf8))
            )
        }
    }

    nonisolated static func createTable(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE window_layouts (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                entries TEXT NOT NULL,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            ) STRICT, WITHOUT ROWID
            """)
    }

    public subscript(id: WindowLayoutID) -> WindowLayout? {
        all.first { $0.id == id }
    }

    @discardableResult
    public func insert(name: String, entries: [WindowLayout.Entry], at now: Date = Date()) throws -> WindowLayout {
        let layout = WindowLayout(id: .make(at: now), name: name, entries: entries)
        let json = try Self.json(entries)
        try writer.write { db in
            try db.execute(
                sql: "INSERT INTO window_layouts (id, name, entries, created_at, updated_at) VALUES (?, ?, ?, ?, ?)",
                arguments: [layout.id.raw, name, json, now, now]
            )
        }
        all.append(layout)
        return layout
    }

    public func update(_ layout: WindowLayout, at now: Date = Date()) throws {
        guard let index = all.firstIndex(where: { $0.id == layout.id }) else { return }
        let json = try Self.json(layout.entries)
        try writer.write { db in
            try db.execute(
                sql: "UPDATE window_layouts SET name = ?, entries = ?, updated_at = ? WHERE id = ?",
                arguments: [layout.name, json, now, layout.id.raw]
            )
        }
        all[index] = layout
    }

    public func delete(_ id: WindowLayoutID) throws {
        try writer.write { db in
            try db.execute(sql: "DELETE FROM window_layouts WHERE id = ?", arguments: [id.raw])
        }
        all.removeAll { $0.id == id }
    }

    private static func json(_ entries: [WindowLayout.Entry]) throws -> String {
        String(decoding: try JSONEncoder().encode(entries), as: UTF8.self)
    }
}
