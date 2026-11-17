import Foundation

/// `app:<bundle id>`, `cmd:<command id>`, or `quicklink:<ulid>`.
public struct ItemID: Hashable, Sendable, CustomStringConvertible {
    public let raw: String

    public init(_ raw: String) {
        self.raw = raw
    }

    public var description: String { raw }
}

/// A built-in command's identity, such as `helm.clipboard-history`.
public struct CommandID: Hashable, Sendable {
    public let raw: String

    public init(_ raw: String) {
        self.raw = raw
    }
}

public enum IconRef: Hashable, Sendable {
    case file(URL)
    case symbol(String)
}

public struct Command: Sendable {
    public let id: CommandID
    public let title: String
    public let subtitle: String?
    public let icon: IconRef
    public let keywords: [String]

    public init(id: CommandID, title: String, subtitle: String? = nil, icon: IconRef, keywords: [String] = []) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.keywords = keywords
    }
}
