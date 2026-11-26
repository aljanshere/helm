import struct Foundation.URL
import HelmCore

enum ItemAction: String {
    case open, showInFinder, copyPath, quit, forceQuit, edit, duplicate, delete, resetRanking
    case toggleFavorite, moveFavoriteUp, moveFavoriteDown, configure, setAlias, setHotkey, disable
    case copyAnswer, copyExpression, copyTranslation, changeSourceLanguage
    case newWindow, openRecent, showPackageContents, copyName, copyBundleID, hide, restart

    /// The id prefix of a file in the Open Recent Files submenu; the rest of the id is the file's path.
    static let recentFilePrefix = "recentFile:"

    private static let titles: [ItemAction: String] = [
        .showInFinder: "Show in Finder", .copyPath: "Copy Path", .quit: "Quit Application",
        .forceQuit: "Force Quit Application", .newWindow: "New Application Window", .openRecent: "Open Recent Files…",
        .showPackageContents: "Show Package Contents", .copyName: "Copy Name",
        .copyBundleID: "Copy Bundle Identifier", .hide: "Hide Application", .restart: "Restart Application",
        .edit: "Edit Quicklink", .duplicate: "Duplicate Quicklink",
        .delete: "Delete Quicklink", .resetRanking: "Reset Ranking", .toggleFavorite: "Add to Favorites",
        .moveFavoriteUp: "Move Up in Favorites", .moveFavoriteDown: "Move Down in Favorites",
        .configure: "Configure Command", .setAlias: "Set Alias", .setHotkey: "Set Hotkey", .disable: "Disable Command",
        .copyAnswer: "Copy Answer", .copyExpression: "Copy Expression", .copyTranslation: "Copy Translation",
        .changeSourceLanguage: "Change Source Language"
    ]

    private static let shortcuts: [ItemAction: Shortcut] = [
        .open: .primaryAction, .showInFinder: .secondaryAction, .copyPath: .copySecondary, .edit: .edit,
        .copyAnswer: .primaryAction, .copyExpression: .copy, .copyTranslation: .primaryAction,
        .openRecent: .openRecent, .showPackageContents: .showPackageContents, .copyName: .copyName,
        .copyBundleID: .copy, .hide: .hide,
        .quit: .quit, .forceQuit: .forceQuit, .restart: .refresh,
        .duplicate: .duplicate, .delete: .delete, .toggleFavorite: .toggleFavorite,
        .moveFavoriteUp: .moveFavoriteUp, .moveFavoriteDown: .moveFavoriteDown, .disable: .disableCommand
    ]

    func action(isFavorite: Bool = false) -> Action {
        let title = self == .toggleFavorite && isFavorite ? "Remove from Favorites" : Self.titles[self] ?? rawValue
        return action(title: title)
    }

    private func action(title: String, icon: IconRef? = nil, kind: ActionKind? = nil) -> Action {
        let shortcut = Self.shortcuts[self].map(ShortcutTable.keys(for:))
        return Action(
            id: rawValue, title: title, shortcut: shortcut, style: self == .delete ? .destructive : .regular,
            kind: kind ?? self.kind, icon: icon
        )
    }

    private var kind: ActionKind {
        switch self {
        case .configure:
            .submenu([ActionSection(title: nil, actions: [Self.setAlias.action(), Self.setHotkey.action()])])
        case .setAlias: .inline(.aliasField)
        case .setHotkey: .inline(.hotkeyRecorder)
        default: .perform
        }
    }

    /// The Open Recent Files submenu: each file opens in the app.
    static func recentFilesMenu(_ files: [URL]) -> Action {
        let actions = files.map { url in
            Action(id: recentFilePrefix + url.path, title: url.lastPathComponent, icon: .file(url))
        }
        let submenu = ActionKind.submenu([ActionSection(title: nil, actions: actions)])
        return openRecent.action(title: titles[openRecent] ?? "", kind: submenu)
    }

    /// Open Recent Files reads its files only when run, because ⌘K and the footer build these actions often.
    private static func appSections(
        for item: RootItem, app: AppRecord, isRunning: Bool, isFavorite: Bool
    ) -> [ActionSection] {
        let recent: [ItemAction] = app.bundleID == nil ? [] : [.openRecent]
        let general = [open.action(title: "Open Application")]
            + ([.newWindow] + recent + [.showInFinder, .showPackageContents]).map { $0.action() }
        let favorite: [ItemAction] = [.toggleFavorite] + (isFavorite ? [.moveFavoriteUp, .moveFavoriteDown] : [])
        let copies: [ItemAction] = [.copyPath, .copyName] + (app.bundleID == nil ? [] : [.copyBundleID])
        let manage: [ItemAction] = (isRunning ? [.hide, .quit, .forceQuit, .restart] : []) + [.disable]
        return [
            ActionSection(title: item.title, actions: general),
            ActionSection(title: nil, actions: favorite.map { $0.action(isFavorite: isFavorite) }),
            ActionSection(title: nil, actions: copies.map { $0.action() }),
            ActionSection(title: nil, actions: [configure.action(), resetRanking.action()]),
            ActionSection(title: nil, actions: manage.map { $0.action() })
        ]
    }

    /// A quicklink opens, edits, duplicates, and deletes; a window layout applies, edits, and deletes.
    private static func savedItemActions(for kind: ItemKind) -> [Action] {
        guard case .windowLayout = kind else {
            return [open.action(title: "Open Quicklink")] + [ItemAction.edit, .duplicate, .delete].map { $0.action() }
        }
        return [
            open.action(title: "Apply Window Layout"), edit.action(title: "Edit Window Layout"),
            delete.action(title: "Delete Window Layout")
        ]
    }

    // One case per item kind, so each new kind adds one.
    // swiftlint:disable:next cyclomatic_complexity
    static func sections(
        for item: RootItem, isRunning: Bool, isFavorite: Bool, pastingTo destination: PasteDestination?
    ) -> [ActionSection] {
        let main: [Action]
        switch item.kind {
        case .calculator:
            // The Calculator row is no command, so it has nothing to favorite, configure, or rank.
            return [ActionSection(title: "Calculator", actions: [copyAnswer.action(), copyExpression.action()])]
        case .translation(let card):
            let languages = ActionKind.submenu([ActionSection(title: nil, actions: SourceLanguages.actions(for: card))])
            let change = changeSourceLanguage.action(title: titles[changeSourceLanguage] ?? "", kind: languages)
            return [ActionSection(title: "Translate", actions: [copyTranslation.action(), change])]
        case .application(let app):
            return appSections(for: item, app: app, isRunning: isRunning, isFavorite: isFavorite)
        case .command, .systemSetting:
            main = [open.action(title: "Open \(item.kind.typeLabel)")]
        case .quicklink, .windowLayout:
            main = savedItemActions(for: item.kind)
        case .file(let file):
            return [ActionSection(title: item.title, actions: FileActions.actions(for: file))]
        case .snippet:
            return [ActionSection(title: item.title, actions: SnippetActions.actions(pastingTo: destination))]
        case .menuItem:
            let run = open.action(title: "Run Menu Item", icon: .symbol("filemenu.and.cursorarrow"))
            return [ActionSection(title: item.title, actions: [run])]
        case .clipboard(let entry):
            let actions = ClipboardAction.actions(for: entry, pastingTo: destination)
            return [ActionSection(title: item.title, actions: actions)]
        case .window:
            return [ActionSection(title: item.title, actions: WindowActions.actions)]
        case .process(let record):
            return [ActionSection(title: item.title, actions: ProcessActions.actions(for: record))]
        case .color:
            // A typed color is no saved item, so it has nothing to configure or rank.
            let copy = open.action(title: "Copy Hex", icon: .symbol("clipboard"))
            return [ActionSection(title: item.title, actions: [copy])]
        }
        let configure: [ItemAction] = [.toggleFavorite] + (isFavorite ? [.moveFavoriteUp, .moveFavoriteDown] : [])
            + [.configure, .disable]
        return [
            ActionSection(title: item.title, actions: main),
            ActionSection(title: nil, actions: configure.map { $0.action(isFavorite: isFavorite) }),
            ActionSection(title: nil, actions: [ItemAction.resetRanking.action()])
        ]
    }
}
