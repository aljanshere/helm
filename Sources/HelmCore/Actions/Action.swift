/// One row of the ⌘K action panel. The first action of an item is its primary action (↵), the second its secondary
/// action (⌘↵).
public struct Action: Equatable, Sendable {
    public let id: String
    public let title: String
    public let shortcut: KeyCombo?
    public let style: ActionStyle
    public let kind: ActionKind
    /// Shown before the title; a paste action shows the icon of where it pastes.
    public let icon: IconRef?
    /// Words the panel's search matches besides the title, such as a language's code.
    public let keywords: [String]

    public init(
        id: String, title: String, shortcut: KeyCombo? = nil, style: ActionStyle = .regular,
        kind: ActionKind = .perform, icon: IconRef? = nil, keywords: [String] = []
    ) {
        self.id = id
        self.title = title
        self.shortcut = shortcut
        self.style = style
        self.kind = kind
        self.icon = icon
        self.keywords = keywords
    }
}

/// The app or Helm window a paste goes to, as the paste actions name and show it.
public struct PasteDestination: Equatable, Sendable {
    public let name: String
    public let icon: IconRef

    public init(name: String, icon: IconRef) {
        self.name = name
        self.icon = icon
    }

    /// "Paste to TextEdit", or plain "Paste" when nothing can take the paste. `suffix` follows the app, as in
    /// "Paste to TextEdit as Plain Text".
    public static func pasteTitle(to destination: PasteDestination?, suffix: String = "") -> String {
        (destination.map { "Paste to \($0.name)" } ?? "Paste") + suffix
    }
}

/// A destructive action has a red title and asks before it runs.
public enum ActionStyle: Equatable, Sendable {
    case regular, destructive
}

/// `.perform` runs the effect its action's `id` names.
public enum ActionKind: Equatable, Sendable {
    case perform
    case submenu([ActionSection])
    case inline(InlineEditor)
}

public enum InlineEditor: Equatable, Sendable {
    case aliasField, hotkeyRecorder
}

public struct ActionSection: Equatable, Sendable {
    public let title: String?
    public let actions: [Action]

    public init(title: String?, actions: [Action]) {
        self.title = title
        self.actions = actions
    }
}
