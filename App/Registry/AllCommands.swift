import HelmCore

enum AllCommands {
    static let registry = CommandRegistry(tables: [QuicklinkCommands.table, AICommands.table, ColorCommands.table])
}
