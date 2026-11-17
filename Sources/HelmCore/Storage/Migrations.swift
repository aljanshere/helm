import GRDB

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
