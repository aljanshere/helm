import HelmCore

enum AllCommands {
    static let registry = CommandRegistry(tables: [QuicklinkCommands.table, ColorCommands.table, SystemCommand.table])
}
