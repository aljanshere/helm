import Foundation

public struct QuicklinkID: Hashable, Sendable {
    public let raw: String

    public init(_ raw: String) {
        self.raw = raw
    }

    /// A ULID: 48 bits of milliseconds since 1970, then 80 random bits, in Crockford base 32.
    static func make(at date: Date) -> QuicklinkID {
        let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
        let milliseconds = UInt64(date.timeIntervalSince1970 * 1000)
        let time = (0..<10).reversed().map { alphabet[Int(milliseconds >> UInt64($0 * 5) & 31)] }
        let random = (0..<16).map { _ in alphabet.randomElement() ?? "0" }
        return QuicklinkID(String(time + random))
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
    /// anything else needs a scheme, such as https: or a deeplink's own.
    public static func url(for link: String) -> URL? {
        let text = link.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("/") || text.hasPrefix("~") {
            return URL(fileURLWithPath: (text as NSString).expandingTildeInPath)
        }
        guard let url = URL(string: text), url.scheme != nil else { return nil }
        return url
    }
}
