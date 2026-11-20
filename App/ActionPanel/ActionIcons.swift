/// The symbol before each action's title, keyed by action id. Ids are the raw values of the action enums
/// (`ItemAction`, `ClipboardAction`, `FileAction`, `WindowAction`, `SnippetAction`, `AIChatAction`) and, on grids,
/// the `Shortcut` a cell action runs. An id with no entry shows no icon, and its title keeps the icon column.
enum ActionIcons {
    private static let symbols: [String: String] = [
        "open": "square.text.square", "showInFinder": "finder", "copyPath": "clipboard", "quit": "xmark.circle",
        "forceQuit": "xmark.octagon", "edit": "pencil", "duplicate": "plus.square.on.square", "delete": "trash",
        "resetRanking": "arrow.counterclockwise", "toggleFavorite": "star", "moveFavoriteUp": "arrow.up",
        "moveFavoriteDown": "arrow.down", "configure": "gearshape", "setAlias": "character.cursor.ibeam",
        "setHotkey": "command", "disable": "nosign", "copyAnswer": "clipboard", "copyExpression": "clipboard",
        "paste": "doc.on.clipboard", "copy": "clipboard", "pastePlainText": "doc.plaintext", "pin": "pin",
        "deleteAll": "trash", "openWith": "arrow.up.forward.app", "quickLook": "eye", "moveToTrash": "trash",
        "switchTo": "macwindow", "minimize": "minus.square", "close": "xmark.square",
        "changeModel": "cpu", "chatSettings": "slider.horizontal.3", "openAISettings": "gearshape",
        "archive": "archivebox", "stopReply": "stop.circle",
        "primaryAction": "doc.on.clipboard", "secondaryAction": "clipboard", "tertiaryAction": "doc.on.clipboard"
    ]

    static func symbol(for action: String) -> String? { symbols[action] }
}
