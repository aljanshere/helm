import HelmCore

enum AllCommands {
    static let registry = CommandRegistry(tables: [
        QuicklinkCommands.table, WindowManagementCommands.table, ColorCommands.table, SystemCommand.table,
        FileCommands.table, EmojiCommands.table, NotesCommand.table, SnippetCommands.table, AICommands.table,
        MenuSearchCommand.table, ClipboardCommands.table, SwitchWindowsCommand.table, KillProcessCommand.table,
        SettingsPage.table,
        PanelPositionCommand.table, OnboardingCommand.table, WindowLayoutCommands.table, ScrollToggle.table
    ])
}
