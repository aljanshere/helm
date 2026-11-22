import GRDB

enum Migrations {
    static let all: [(id: String, migrate: @Sendable (Database) throws -> Void)] = [
        ("frecency_v1", FrecencyRepository.createTable),
        ("settings_v1", SettingsStore.createTable),
        ("preferences_v1", PreferencesRepository.createTable),
        ("quicklinks_v1", QuicklinksRepository.createTable),
        ("quicklinks_v2_seed", QuicklinksRepository.seedSearchGoogle),
        ("currency_v1", CurrencyRatesRepository.createTable),
        ("notes_v1_hotkey", NotesHotkey.seed),
        ("ai_v1", ChatRepository.createTables),
        ("ai_v2_seed", ChatRepository.seedAskAIFallback),
        ("snippets_v1", SnippetsRepository.createTable),
        ("clipboard_v1", ClipboardRepository.createTables),
        ("ai_v3", ChatRepository.addInstructionsAndArchive),
        ("ai_v4", ChatRepository.allowThinkingRows),
        ("clipboard_v2", ClipboardRepository.allowEmails),
        ("window_layouts_v1", WindowLayoutsRepository.createTable)
    ]

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        for migration in all {
            migrator.registerMigration(migration.id, migrate: migration.migrate)
        }
        return migrator
    }
}
