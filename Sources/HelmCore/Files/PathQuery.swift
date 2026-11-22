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

public enum PathRanker {
    public static let limit = 50

    /// Names that start with `prefix`, ignoring case and diacritics: the exact name first, then the newest, then by
    /// name.
    public static func rank(_ entries: [PathEntry], prefix: String) -> [PathEntry] {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let matches = prefix.isEmpty ? entries : entries.filter { entry in
            entry.name.range(of: prefix, options: options.union(.anchored)) != nil
        }
        let ranked = matches.map { (entry: $0, exact: $0.name.compare(prefix, options: options) == .orderedSame) }
            .sorted { lhs, rhs in
                if lhs.exact != rhs.exact { return lhs.exact }
                let (left, right) = (lhs.entry.modified ?? .distantPast, rhs.entry.modified ?? .distantPast)
                if left != right { return left > right }
                return lhs.entry.name.localizedStandardCompare(rhs.entry.name) == .orderedAscending
            }
        return ranked.prefix(limit).map(\.entry)
    }
}
