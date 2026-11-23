import Foundation

/// What helmctl may do on a real Mac's desktop, where every other app, file, clipboard, and setting is its owner's.
public enum DesktopPolicy {
    /// Commands that reach only Helm Verify and the lane's folder. `ax` may read only Helm's panel. These perf probes
    /// post keys only through the guard; the others open Settings or other apps, or need seeded data.
    public static let commands: Set<String> = [
        "launch", "quit", "teardown", "snap", "hotkey", "key", "type", "ax panel", "press", "shot", "click", "dclick",
        "caret", "perf idle", "perf keystroke", "perf hotkey", "perf cmdk"
    ]

    /// Helm Verify builds, such as `com.aljan.helm.verify` and `com.aljan.helm.verify-noperm`, never the owner's Helm.
    public static func isVerifyBundleID(_ id: String) -> Bool {
        id.range(of: #"^com\.aljan\.helm\.verify([.-][A-Za-z0-9.-]+)?$"#, options: .regularExpression) != nil
    }

    /// Whether `path` lies inside `folder`, with symlinks, `.` and `..` resolved on both sides, so a symlink in the
    /// lane folder cannot lead outside it.
    public static func isInside(_ path: String, _ folder: String) -> Bool {
        resolved(path).hasPrefix(resolved(folder) + "/")
    }

    /// The kernel's real path of the longest part that exists, then the parts that do not exist yet, such as a
    /// `--data` folder before launch. Foundation's symlink resolution gives up on such a path, and its standardizing
    /// drops `/private` only from paths that exist, so neither compares safely. A `.` or `..` after a missing part
    /// could lead back through a symlink, so it resolves to "", which lies inside no folder.
    static func resolved(_ path: String) -> String {
        let parts = URL(fileURLWithPath: path).path.split(separator: "/").map(String.init)
        for count in stride(from: parts.count, through: 0, by: -1) {
            guard let pointer = realpath("/" + parts.prefix(count).joined(separator: "/"), nil) else { continue }
            defer { free(pointer) }
            let missing = parts.dropFirst(count)
            guard !missing.contains(where: { $0 == "." || $0 == ".." }) else { return "" }
            return ([String(cString: pointer)] + missing).joined(separator: "/")
        }
        return ""
    }

    /// A lane name becomes a folder the driver writes and teardown deletes, so it must stay one plain folder name.
    public static func isLaneName(_ name: String) -> Bool {
        name.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]*$"#, options: .regularExpression) != nil
    }
}
