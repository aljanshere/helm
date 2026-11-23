import Foundation

/// The documents an app opened lately, the list macOS shows under its File › Open Recent menu.
public enum RecentDocuments {
    /// macOS keeps one keyed archive per app here, named `<bundle id>.sfl4` since macOS 27 and `.sfl3` before.
    public static let folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments"
    )

    private static let archiveClasses: [AnyClass] = [
        NSDictionary.self, NSArray.self, NSData.self, NSString.self, NSNumber.self, NSUUID.self, NSDate.self
    ]

    /// Most recent first. Files that no longer exist are left out, and an unreadable list reads as empty.
    public static func urls(for bundleID: String, in folder: URL = folder) -> [URL] {
        let files = ["sfl4", "sfl3"].map { folder.appendingPathComponent("\(bundleID.lowercased()).\($0)") }
        guard let data = files.lazy.compactMap({ try? Data(contentsOf: $0) }).first else { return [] }
        return urls(fromArchive: data).filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// The archive is a dictionary whose `items` each hold a `Bookmark`. Reading the path from the bookmark, without
    /// resolving it, never touches the disk or mounts a volume.
    static func urls(fromArchive data: Data) -> [URL] {
        let root = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: archiveClasses, from: data) as? [String: Any]
        let items = root?["items"] as? [[String: Any]] ?? []
        return items.compactMap { item in
            guard let bookmark = item["Bookmark"] as? Data,
                  let path = URL.resourceValues(forKeys: [.pathKey], fromBookmarkData: bookmark)?.path
            else { return nil }
            return URL(fileURLWithPath: path)
        }
    }
}
