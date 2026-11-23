import ErrorReports
import Foundation
import GRDB
import os

/// The `window_layouts` table, one row per layout with its entries as a JSON blob. Read once at launch and written
/// through on every change.
@MainActor
public final class WindowLayoutsRepository {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "windows")
    private let writer: any DatabaseWriter
    public private(set) var all: [WindowLayout]

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        let rows = try writer.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM window_layouts ORDER BY created_at")
        }
        // A row that no longer decodes, such as one naming a renamed command, stays in the table but out of the list,
        // so it cannot stop Helm from starting.
        all = rows.compactMap { row in
            let id: String = row["id"]
            do {
                let entries = try JSONDecoder().decode([WindowLayout.Entry].self, from: row["entries"] as Data)
                return WindowLayout(id: WindowLayoutID(id), name: row["name"], entries: entries)
            } catch {
                Self.log.reportError("layout.read failed id=\(id, privacy: .public): \(error, privacy: .public)")
                return nil
            }
        }
    }

    nonisolated static func createTable(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE window_layouts (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                entries BLOB NOT NULL,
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
        let json = try JSONEncoder().encode(entries)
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
        let json = try JSONEncoder().encode(layout.entries)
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
}
