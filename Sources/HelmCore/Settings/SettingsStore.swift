import GRDB
import os

/// The `settings` table, read once at launch and written through on every change.
@MainActor
public final class SettingsStore {
    private let writer: any DatabaseWriter
    private let log = Logger(subsystem: "com.aljan.helm", category: "settings")
    private var stored: [String: String]

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        stored = try writer.read { db in
            try Dictionary(uniqueKeysWithValues: Row.fetchAll(db, sql: "SELECT key, value FROM settings").map {
                ($0["key"] as String, $0["value"] as String)
            })
        }
    }

    nonisolated static func createTable(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE settings (key TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL) STRICT, WITHOUT ROWID
            """)
    }

    public func value<Value>(_ key: SettingKey<Value>) -> Value {
        guard let text = stored[key.name] else { return key.defaultValue }
        guard let value = key.parse(text) else {
            log.error("setting \(key.name, privacy: .public) has unreadable value \(text, privacy: .public)")
            return key.defaultValue
        }
        return value
    }

    public func set<Value>(_ value: Value, for key: SettingKey<Value>) throws {
        let text = key.format(value)
        try writer.write { db in
            try db.execute(
                sql: "INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)", arguments: [key.name, text]
            )
        }
        stored[key.name] = text
        log.notice("setting.saved \(key.name, privacy: .public)=\(text, privacy: .public)")
    }
}
