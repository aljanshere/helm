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

/// A color token from the spec's color table.
public enum TileColor: Hashable, Sendable {
    case gray, red, pink, blue, orange
}

public enum IconRef: Hashable, Sendable {
    case file(URL)
    case symbol(String)
    /// A built-in command's white symbol on a tile filled with its color token.
    case tile(symbol: String, color: TileColor)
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

    public init(
        id: CommandID, title: String, subtitle: String? = nil, icon: IconRef, keywords: [String] = [],
        fallback: FallbackSupport = .none
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.keywords = keywords
        self.fallback = fallback
    }
}
