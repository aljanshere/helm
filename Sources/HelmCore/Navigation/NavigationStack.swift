/// Which Escape row applies once the search field is empty.
public enum NavigationContext: Equatable, Sendable {
    case root, pushed, openedByHotkey
}

public struct Screen<Content> {
    public let command: CommandID
    public let content: Content
    /// The text the field held when another screen covered this one.
    public internal(set) var searchText: String
    /// Esc on this screen closes the panel.
    public let openedByHotkey: Bool
}

extension Screen: Sendable where Content: Sendable {}

/// Empty means root search. Each push saves the field text of the screen it covers, and each pop gives it back.
public struct NavigationStack<Content> {
    public private(set) var screens: [Screen<Content>] = []
    private var rootSearchText = ""

    public init() {}

    public var top: Screen<Content>? { screens.last }

    public var context: NavigationContext {
        guard let top else { return .root }
        return top.openedByHotkey ? .openedByHotkey : .pushed
    }

    public mutating func push(_ content: Content, command: CommandID, covering searchText: String) {
        if screens.isEmpty {
            rootSearchText = searchText
        } else {
            screens[screens.count - 1].searchText = searchText
        }
        screens.append(Screen(command: command, content: content, searchText: "", openedByHotkey: false))
    }

    /// A command hotkey opens its screen alone over an empty root search. Returns the screens it replaced.
    public mutating func open(_ content: Content, byHotkeyOf command: CommandID) -> [Screen<Content>] {
        let replaced = popToRoot()
        screens = [Screen(command: command, content: content, searchText: "", openedByHotkey: true)]
        return replaced
    }

    /// Returns the popped screen and the search text of the screen below it.
    public mutating func pop() -> (popped: Screen<Content>, searchText: String)? {
        guard let popped = screens.popLast() else { return nil }
        return (popped, top?.searchText ?? rootSearchText)
    }

    /// Pop to root also clears the root search text. Returns the popped screens, top first.
    @discardableResult
    public mutating func popToRoot() -> [Screen<Content>] {
        let popped = screens.reversed() as [Screen<Content>]
        screens = []
        rootSearchText = ""
        return popped
    }
}
