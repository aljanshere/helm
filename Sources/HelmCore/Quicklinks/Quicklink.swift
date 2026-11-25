import Foundation

public struct QuicklinkID: Hashable, Sendable {
    public let raw: String

    public init(_ raw: String) {
        self.raw = raw
    }

    static func make(at date: Date) -> QuicklinkID {
        QuicklinkID(ulid(at: date))
    }
}

public struct Quicklink: Equatable, Sendable {
    public let id: QuicklinkID
    public var name: String
    public var link: String
    /// The bundle identifier of the Open With app; nil opens the link in its default app.
    public var openWith: String?

    public init(id: QuicklinkID, name: String, link: String, openWith: String? = nil) {
        self.id = id
        self.name = name
        self.link = link
        self.openWith = openWith
    }

    public var itemID: ItemID { ItemID("quicklink:\(id.raw)") }

    /// `link` is a link with its placeholders filled in. A path that starts with "/" or "~" is a file or folder;
    /// anything else needs a scheme, such as https: or a deeplink's own. A line break inside the link is dropped,
    /// because the Link field wraps and keeps a pasted one.
    public static func url(for link: String) -> URL? {
        let text = link.filter { !$0.isNewline }.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("/") || text.hasPrefix("~") {
            return URL(fileURLWithPath: (text as NSString).expandingTildeInPath)
        }
        guard let url = URL(string: text), url.scheme != nil else { return nil }
        return url
    }
}
