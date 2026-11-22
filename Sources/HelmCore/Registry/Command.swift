import Foundation

public struct ItemID: Hashable, Sendable, CustomStringConvertible {
    public let raw: String

    public init(_ raw: String) {
        self.raw = raw
    }

    public var description: String { raw }
}

public struct CommandID: Hashable, Sendable {
    public let raw: String

    public init(_ raw: String) {
        self.raw = raw
    }
}

/// The feature a built-in command belongs to. Its tile color comes from the group, through one table in the app.
public enum TileGroup: Hashable, Sendable {
    case helm, system, aiChat, clipboard, files, snippets, notes, emoji, quicklinks, windows, menuBar, color
    /// A gray tile under a glyph in the text color, for a row that shows content, such as a clipboard entry.
    case content
}

public enum IconRef: Hashable, Sendable {
    case file(URL)
    case symbol(String)
    /// A built-in command's white symbol on a tile filled with its group's color.
    case tile(symbol: String, group: TileGroup)
    /// A rounded square filled with a color that `ColorValue` parses, such as a copied "#FF6363".
    case swatch(String)
    /// A picture file shown small, such as a copied image.
    case thumbnail(URL)
    /// A window command's tile, whose white glyph shows where the window goes.
    case window(WindowCommand)
}

/// A command that takes the query can be a fallback, which opens it with the root search text.
public enum FallbackSupport: Sendable {
    case none, takesQuery
}

public struct Command: Sendable {
    public let id: CommandID
    public let title: String
    public let subtitle: String?
    public let icon: IconRef
    public let keywords: [String]
    public let fallback: FallbackSupport
    /// Shown as fields in the search bar while the command is selected, as a quicklink's are.
    public let arguments: [LinkTemplate.Argument]

    public init(
        id: CommandID, title: String, subtitle: String? = nil, icon: IconRef, keywords: [String] = [],
        fallback: FallbackSupport = .none, arguments: [LinkTemplate.Argument] = []
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.keywords = keywords
        self.fallback = fallback
        self.arguments = arguments
    }
}
