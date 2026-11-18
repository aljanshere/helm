import HelmCore

enum AllCommands {
    static let registry = CommandRegistry(tables: [
        QuicklinkCommands.table, WindowManagementCommands.table, ColorCommands.table, SystemCommand.table,
        EmojiCommands.table
    ])
}
