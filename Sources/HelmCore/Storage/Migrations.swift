import GRDB

/// Ids are `<feature>_v<n>`, so sibling PRs never pick the same one. A migration never changes after it lands.
enum Migrations {
    static let all: [(id: String, migrate: @Sendable (Database) throws -> Void)] = [
        ("frecency_v1", FrecencyRepository.createTable)
    ]

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        for migration in all {
            migrator.registerMigration(migration.id, migrate: migration.migrate)
        }
        return migrator
    }
}
