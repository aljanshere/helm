import HelmCore

enum AppAction: String {
    case open, showInFinder, copyPath, quit, forceQuit, resetRanking
    case toggleFavorite, moveFavoriteUp, moveFavoriteDown, configure, setAlias, setHotkey, disable

    private static let titles: [AppAction: String] = [
        .open: "Open Application", .showInFinder: "Show in Finder", .copyPath: "Copy Path", .quit: "Quit Application",
        .forceQuit: "Force Quit Application", .resetRanking: "Reset Ranking", .toggleFavorite: "Add to Favorites",
        .moveFavoriteUp: "Move Up in Favorites", .moveFavoriteDown: "Move Down in Favorites",
        .configure: "Configure Command", .setAlias: "Set Alias", .setHotkey: "Set Hotkey", .disable: "Disable Command"
    ]

    private static let shortcuts: [AppAction: Shortcut] = [
        .open: .primaryAction, .showInFinder: .secondaryAction, .copyPath: .copy, .toggleFavorite: .toggleFavorite,
        .moveFavoriteUp: .moveFavoriteUp, .moveFavoriteDown: .moveFavoriteDown, .disable: .disableCommand
    ]

    func action(isFavorite: Bool = false) -> Action {
        let title = self == .toggleFavorite && isFavorite ? "Remove from Favorites" : Self.titles[self] ?? rawValue
        let shortcut = Self.shortcuts[self].map(ShortcutTable.keys(for:))
        return Action(id: rawValue, title: title, shortcut: shortcut, kind: kind)
    }

    private var kind: ActionKind {
        switch self {
        case .configure:
            .submenu([ActionSection(title: nil, actions: [AppAction.setAlias.action(), AppAction.setHotkey.action()])])
        case .setAlias: .inline(.aliasField)
        case .setHotkey: .inline(.hotkeyRecorder)
        default: .perform
        }
    }

    static func sections(for app: AppRecord, isRunning: Bool, isFavorite: Bool) -> [ActionSection] {
        let main: [AppAction] = [.open, .showInFinder, .copyPath] + (isRunning ? [.quit, .forceQuit] : [])
        let configure: [AppAction] = [.toggleFavorite] + (isFavorite ? [.moveFavoriteUp, .moveFavoriteDown] : [])
            + [.configure, .disable]
        return [
            ActionSection(title: app.displayName, actions: main.map { $0.action() }),
            ActionSection(title: nil, actions: configure.map { $0.action(isFavorite: isFavorite) }),
            ActionSection(title: nil, actions: [AppAction.resetRanking.action()])
        ]
    }
}
