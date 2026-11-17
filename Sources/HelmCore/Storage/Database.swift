import Foundation
import GRDB

public enum HelmDatabase {
    /// Opens `helm.sqlite` in the data folder in WAL mode and runs every pending migration.
    public static func open(in directory: URL) throws -> DatabasePool {
        let pool = try DatabasePool(path: directory.appending(path: "helm.sqlite").path)
        try Migrations.migrator.migrate(pool)
        return pool
    }
}
