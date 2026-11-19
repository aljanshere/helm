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
        try Migrations.migrator.migrate(pool)
        return pool
    }
}
