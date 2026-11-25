public enum Shortcut: CaseIterable, Sendable {
    case toggleLauncher, primaryAction, secondaryAction, previousRow, nextRow, previousSection, nextSection
    case escape, popToRoot, toggleActionPanel, toggleAboutMenu, openSettings, closeWindow
    case toggleFavorite, moveFavoriteUp, moveFavoriteDown, disableCommand, copy, edit, duplicate, pin
    case delete, deleteAll, quickLook, filterDropdown, nextField, previousField
    case tertiaryAction, previousCell, nextCell, pasteAsPlainText
    case openRecent, showPackageContents, copySecondary, copyName, hide, quit, forceQuit, refresh, create
}

/// The keyboard table of `docs/spec.md`.
public enum ShortcutTable {
    public static let bindings: [(keys: KeyCombo, shortcut: Shortcut)] = [
        ("opt+space", .toggleLauncher), ("return", .primaryAction), ("cmd+return", .secondaryAction),
        ("up", .previousRow), ("ctrl+p", .previousRow), ("down", .nextRow), ("ctrl+n", .nextRow),
        ("cmd+up", .previousSection), ("cmd+down", .nextSection), ("esc", .escape), ("cmd+esc", .popToRoot),
        ("cmd+k", .toggleActionPanel), ("shift+cmd+k", .toggleAboutMenu), ("cmd+,", .openSettings),
        ("cmd+w", .closeWindow), ("cmd+q", .closeWindow), ("shift+cmd+f", .toggleFavorite),
        ("shift+cmd+up", .moveFavoriteUp),
        ("shift+cmd+down", .moveFavoriteDown), ("shift+cmd+d", .disableCommand), ("shift+cmd+c", .copy),
        ("cmd+e", .edit), ("cmd+d", .duplicate), ("cmd+.", .pin), ("ctrl+x", .delete), ("ctrl+shift+x", .deleteAll),
        ("cmd+y", .quickLook), ("cmd+p", .filterDropdown), ("tab", .nextField),
        ("shift+tab", .previousField), ("shift+cmd+return", .tertiaryAction), ("left", .previousCell),
        ("right", .nextCell), ("opt+return", .pasteAsPlainText), ("cmd+o", .openRecent),
        ("opt+cmd+i", .showPackageContents), ("opt+cmd+c", .copySecondary), ("ctrl+cmd+c", .copyName),
        ("shift+cmd+h", .hide), ("ctrl+shift+q", .quit), ("ctrl+opt+shift+q", .forceQuit), ("cmd+r", .refresh),
        ("cmd+n", .create)
    ].map { text, shortcut in
        guard let keys = KeyCombo(text) else { preconditionFailure("\(text) is not a key combination") }
        return (keys, shortcut)
    }

    private static let byKeys = Dictionary(bindings.map { ($0.keys, $0.shortcut) }) { first, _ in first }

    public static func shortcut(for keys: KeyCombo) -> Shortcut? {
        byKeys[keys]
    }

    private static let numbers = Dictionary(uniqueKeysWithValues: (1...9).compactMap { number in
        KeyCombo("cmd+\(number)").map { ($0, number) }
    })

    /// ⌘1 to ⌘9 open the first nine results.
    public static func number(for keys: KeyCombo) -> Int? {
        numbers[keys]
    }

    public static func keys(for shortcut: Shortcut) -> KeyCombo {
        guard let binding = bindings.first(where: { $0.shortcut == shortcut }) else {
            preconditionFailure("\(shortcut) has no binding")
        }
        return binding.keys
    }
}
