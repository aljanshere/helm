import Foundation
import GRDB

public enum HelmDatabase {
    public static func open(in directory: URL) throws -> DatabasePool {
        let pool = try DatabasePool(path: directory.appending(path: "helm.sqlite").path)
        try Migrations.migrator.migrate(pool)
        return pool
    }
}
