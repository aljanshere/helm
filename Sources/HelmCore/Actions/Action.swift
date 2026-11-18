/// One row of the ⌘K action panel. The first action of an item is its primary action (↵), the second its secondary
/// action (⌘↵).
public struct Action: Equatable, Sendable {
    public let id: String
    public let title: String
    public let shortcut: KeyCombo?
    public let kind: ActionKind

    public init(id: String, title: String, shortcut: KeyCombo? = nil, kind: ActionKind = .perform) {
        self.id = id
        self.title = title
        self.shortcut = shortcut
        self.kind = kind
    }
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
