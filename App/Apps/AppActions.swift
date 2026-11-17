import HelmCore

enum AppAction: String {
    case open, showInFinder, copyPath, quit, forceQuit, resetRanking

    var action: Action {
        switch self {
        case .open: Action(id: rawValue, title: "Open Application", shortcut: ShortcutTable.keys(for: .primaryAction))
        case .showInFinder:
            Action(id: rawValue, title: "Show in Finder", shortcut: ShortcutTable.keys(for: .secondaryAction))
        case .copyPath: Action(id: rawValue, title: "Copy Path", shortcut: ShortcutTable.keys(for: .copy))
        case .quit: Action(id: rawValue, title: "Quit Application")
        case .forceQuit: Action(id: rawValue, title: "Force Quit Application")
        case .resetRanking: Action(id: rawValue, title: "Reset Ranking")
        }
    }

    static func sections(for app: AppRecord, isRunning: Bool) -> [ActionSection] {
        let main: [AppAction] = [.open, .showInFinder, .copyPath] + (isRunning ? [.quit, .forceQuit] : [])
        return [
            ActionSection(title: app.displayName, actions: main.map(\.action)),
            ActionSection(title: nil, actions: [AppAction.resetRanking.action])
        ]
    }
}
