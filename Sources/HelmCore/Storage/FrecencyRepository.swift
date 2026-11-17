import Foundation
import GRDB

public struct FrecencyRepository: Sendable {
    private let writer: any DatabaseWriter

    public init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    static func createTable(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE frecency (
                item_id TEXT NOT NULL PRIMARY KEY,
                frecency_date REAL NOT NULL,
                search_terms TEXT NOT NULL,
                opened_at TEXT NOT NULL
            ) STRICT, WITHOUT ROWID
            """)
    }

    public func all() throws -> [ItemID: FrecencyRecord] {
        let rows = try writer.read { db in try Row.fetchAll(db, sql: "SELECT * FROM frecency") }
        let records = try rows.map { row in
            FrecencyRecord(
                item: ItemID(row["item_id"]),
                frecencyDate: row["frecency_date"],
                searchTerms: try JSONDecoder().decode([String].self, from: Data((row["search_terms"] as String).utf8)),
                openedAt: row["opened_at"]
            )
        }
        return Dictionary(uniqueKeysWithValues: records.map { ($0.item, $0) })
    }

    public func delete(_ item: ItemID) async throws {
        try await writer.write { db in
            try db.execute(sql: "DELETE FROM frecency WHERE item_id = ?", arguments: [item.raw])
        }
    }

    public func save(_ record: FrecencyRecord) async throws {
        let terms = String(bytes: try JSONEncoder().encode(record.searchTerms), encoding: .utf8)
        try await writer.write { db in
            try db.execute(
                sql: """
                    INSERT OR REPLACE INTO frecency (item_id, frecency_date, search_terms, opened_at)
                    VALUES (?, ?, ?, ?)
                    """,
                arguments: [record.item.raw, record.frecencyDate, terms, record.openedAt]
            )
        }
    }
}
