import Foundation
import HelmCore

/// Scans the application folders off the main actor and hands back an immutable snapshot.
actor AppIndex {
    private static let folders = [
        "/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications").path,
        "/System/Library/CoreServices/Applications"
    ].map { URL(fileURLWithPath: $0, isDirectory: true) }

    private var scans: [URL: (modified: Date, apps: [AppRecord])] = [:]

    /// Rescans only the folders whose modification date changed since the last call. Returns nil when none did.
    func refresh() -> [AppRecord]? {
        var changed = false
        for folder in Self.folders {
            let modified = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]))?
                .contentModificationDate ?? .distantPast
            guard scans[folder]?.modified != modified else { continue }
            scans[folder] = (modified, Self.scan(folder))
            changed = true
        }
        guard changed else { return nil }
        var seen = Set<String>()
        return Self.folders.flatMap { scans[$0]?.apps ?? [] }.filter { app in
            app.bundleID.map { seen.insert($0).inserted } ?? true
        }
    }

    private static func scan(_ folder: URL) -> [AppRecord] {
        let entries = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )) ?? []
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
