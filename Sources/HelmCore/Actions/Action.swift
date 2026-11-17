/// One row of the ⌘K action panel. The first action of an item is its primary action (↵), the second its secondary
/// action (⌘↵).
public struct Action: Equatable, Sendable {
    public let id: String
    public let title: String
    public let shortcut: KeyCombo?

    public init(id: String, title: String, shortcut: KeyCombo? = nil) {
        self.id = id
        self.title = title
        self.shortcut = shortcut
    }
}

public struct ActionSection: Equatable, Sendable {
    public let title: String?
    public let actions: [Action]

    public init(title: String?, actions: [Action]) {
        self.title = title
        self.actions = actions
    }
}
