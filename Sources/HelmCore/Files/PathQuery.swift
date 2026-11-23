import Foundation

/// A root search query that names a place on disk: `~`, `~/…`, or `/…` after leading spaces.
public struct PathQuery: Equatable, Sendable {
    /// The folder whose children match, standardized, with `~` expanded.
    public let folder: URL
    /// The query through its last `/`, as typed, so Tab keeps the user's `~`. A bare `~` gives its parent's full path.
    public let typedFolder: String
    /// The text after the last `/`. A lone `.` names the folder itself, so it reads as "".
    public let prefix: String

    public init?(_ query: String, home: URL) {
        let text = String(query.drop { $0 == " " })
        if text == "~" {
            let parent = home.standardizedFileURL.deletingLastPathComponent()
            folder = parent
            typedFolder = parent.path.hasSuffix("/") ? parent.path : parent.path + "/"
            prefix = home.standardizedFileURL.lastPathComponent
            return
        }
        guard text.hasPrefix("~/") || text.hasPrefix("/"), let slash = text.lastIndex(of: "/") else { return nil }
        typedFolder = String(text[...slash])
        let last = String(text[text.index(after: slash)...])
        prefix = last == "." ? "" : last
        let expanded = typedFolder.hasPrefix("~") ? home.path + typedFolder.dropFirst() : typedFolder
        folder = URL(fileURLWithPath: expanded, isDirectory: true).standardizedFileURL
    }

    /// The field text Tab sets for a child: a folder ends in `/`, so its children list next.
    public func completion(name: String, isDirectory: Bool) -> String {
        typedFolder + name + (isDirectory ? "/" : "")
    }

    /// What Tab does in root search for `query`, or nil when it names no path and Tab opens Quick AI. A path never
    /// goes to Quick AI. `selected` is the selected row's file, from rows drawn with the typed folder's listing.
    public static func tab(
        for query: String, home: URL, isListed: (URL) -> Bool, selected: FileResult?
    ) -> PathTab? {
        guard let path = PathQuery(query, home: home) else { return nil }
        guard isListed(path.folder) else { return .wait(path.folder) }
        guard let selected, selected.url != path.folder else { return .stay }
        let completion = path.completion(name: selected.name, isDirectory: selected.url.hasDirectoryPath)
        return completion == query ? .stay : .complete(completion)
    }
}

public enum PathTab: Equatable, Sendable {
    /// The typed folder's listing has not landed, so Tab completes once it does. A hung volume never lands it.
    case wait(URL)
    case complete(String)
    /// Nothing to complete: the folder is missing or unreadable, or the field already reads the selected row.
    case stay
}

public struct PathEntry: Equatable, Sendable {
    /// Ends in `/` exactly when `isDirectory` is true.
    public let url: URL
    public let name: String
    /// True for a folder or a link to one; false for a package such as an app, which opens as a file.
    public let isDirectory: Bool
    public let modified: Date?

    public init(url: URL, name: String, isDirectory: Bool, modified: Date?) {
        self.url = url
        self.name = name
        self.isDirectory = isDirectory
        self.modified = modified
    }
}

public enum PathLister {
    private static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .contentModificationDateKey
    ]

    private static func linkTarget(of link: URL) -> URLResourceValues? {
        let manager = FileManager.default
        guard let destination = try? manager.destinationOfSymbolicLink(atPath: link.path) else { return nil }
        let target = URL(fileURLWithPath: destination, relativeTo: link.deletingLastPathComponent())
        return try? target.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
    }

    /// Every child, hidden ones included. Nil when the folder is missing or unreadable.
    public static func entries(in folder: URL) -> [PathEntry]? {
        // Listing a URL does not follow a link, so a typed `link/` or `self/` (a link to `.`) is read at its target.
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: folder.resolvingSymlinksInPath(), includingPropertiesForKeys: keys, options: []
        ) else { return nil }
        return urls.map { url in
            let values = try? url.resourceValues(forKeys: Set(keys))
            // A link reports on itself, so its target is read. `resolvingSymlinksInPath` maps /private/tmp back to
            // /tmp, which is the link again.
            let target = values?.isSymbolicLink == true ? linkTarget(of: url) : values
            let isDirectory = target?.isDirectory == true && target?.isPackage != true
            let name = url.lastPathComponent
            return PathEntry(
                url: folder.appending(path: name, directoryHint: isDirectory ? .isDirectory : .notDirectory),
                name: name, isDirectory: isDirectory, modified: values?.contentModificationDate
            )
        }
    }
}

/// A folder's children, sorted and folded once off the main thread, so each typed key only walks them.
public struct PathListing: Sendable {
    /// About ten rows show in the panel, so a few more are enough to scroll to.
    public static let limit = 12

    /// The newest first, then by name.
    public let entries: [PathEntry]
    private let folded: [String]
    private let exact: [String: [Int]]

    public init(_ entries: [PathEntry]) {
        self.entries = entries.sorted { lhs, rhs in
            let (left, right) = (lhs.modified ?? .distantPast, rhs.modified ?? .distantPast)
            if left != right { return left > right }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
        let folded = self.entries.map { Self.fold($0.name) }
        self.folded = folded
        exact = Dictionary(grouping: folded.indices) { folded[$0] }
    }

    private static func fold(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Names that start with `prefix`, ignoring case and diacritics: the exact name first, then in listing order.
    public func rank(prefix: String) -> [PathEntry] {
        let key = Self.fold(prefix)
        let exactRows = (exact[key] ?? []).map { entries[$0] }
        let matches = folded.indices.lazy
            .filter { folded[$0] != key && folded[$0].utf8.starts(with: key.utf8) }
            .map { entries[$0] }
        return Array((exactRows + matches.prefix(Self.limit)).prefix(Self.limit))
    }
}
