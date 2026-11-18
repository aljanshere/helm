/// One leaf item of the frontmost app's menu bar, with the titles from its top-level menu down to itself.
public struct MenuItemRecord: Equatable, Sendable {
    public let path: [String]
    public let shortcut: MenuShortcut?
    public let isEnabled: Bool

    public init(path: [String], shortcut: MenuShortcut?, isEnabled: Bool) {
        self.path = path
        self.shortcut = shortcut
        self.isEnabled = isEnabled
    }

    /// The row title, such as "Format › Font › Bold".
    public var displayPath: String { path.joined(separator: " › ") }
}
