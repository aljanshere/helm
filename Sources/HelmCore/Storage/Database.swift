import Foundation
import GRDB

public enum HelmDatabase {
    public static func open(in directory: URL) throws -> DatabasePool {
        var configuration = Configuration()
        // Deleted clipboard text must not stay readable in free pages.
        configuration.prepareDatabase { db in try db.execute(sql: "PRAGMA secure_delete = ON") }
        // A TRUNCATE checkpoint waits for open reads instead of failing at once.
        configuration.busyMode = .timeout(2)
        let pool = try DatabasePool(path: directory.appending(path: "helm.sqlite").path, configuration: configuration)
        let isNew = try pool.read { try Migrations.migrator.appliedIdentifiers($0).isEmpty }
        try Migrations.migrator.migrate(pool)
        // A data folder from before onboarding existed has no row, so only a new install shows it.
        if isNew {
            try pool.write { db in
                try db.execute(
                    sql: "INSERT INTO settings (key, value) VALUES (?, 'true')",
                    arguments: [SettingKey<Bool>.showOnboarding.name]
                )
            }
        }
        return pool
    }
}
