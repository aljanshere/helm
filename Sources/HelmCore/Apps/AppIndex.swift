import Foundation

public actor AppIndex {
    public static let defaultFolders = [
        "/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications").path,
        "/System/Library/CoreServices/Applications",
        // Finder sits among dozens of system helper apps, so the entry is the app itself, not its folder.
        "/System/Library/CoreServices/Finder.app"
    ].map { URL(fileURLWithPath: $0, isDirectory: true) }

    private let folders: [URL]
    private var scans: [URL: (modified: Date, apps: [AppRecord])] = [:]

    public init(folders: [URL] = AppIndex.defaultFolders) {
        self.folders = folders
    }

    public func refreshIfChanged() -> [AppRecord]? {
        var changed = false
        for folder in folders {
            // URL.resourceValues caches on the URL, so a stored folder URL would never see a new date.
            let attributes = try? FileManager.default.attributesOfItem(atPath: folder.path)
            let modified = attributes?[.modificationDate] as? Date ?? .distantPast
            guard scans[folder]?.modified != modified else { continue }
            scans[folder] = (modified, Self.scan(folder))
            changed = true
        }
        guard changed else { return nil }
        var seen = Set<String>()
        return folders.flatMap { scans[$0]?.apps ?? [] }.filter { app in
            app.bundleID.map { seen.insert($0).inserted } ?? true
        }
    }

    private static func scan(_ folder: URL) -> [AppRecord] {
        // /Applications/Safari.app is a symlink with the hidden flag, so hidden entries stay in.
        let entries = folder.pathExtension == "app" ? [folder]
            : (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return entries.filter { $0.pathExtension == "app" }.map { url in
            let info = NSDictionary(contentsOf: url.appending(path: "Contents/Info.plist"))
            // The localized name keeps ".app" when the user shows all file extensions.
            let shown = FileManager.default.displayName(atPath: url.path)
            return AppRecord(
                bundleID: info?["CFBundleIdentifier"] as? String,
                url: url,
                name: info?["CFBundleName"] as? String ?? url.deletingPathExtension().lastPathComponent,
                displayName: shown.hasSuffix(".app") ? String(shown.dropLast(4)) : shown
            )
        }
    }
}
