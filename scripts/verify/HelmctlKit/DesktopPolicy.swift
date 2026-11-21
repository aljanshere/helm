import Foundation

/// What helmctl may do on a real Mac's desktop, where every other app, file, clipboard, and setting is its owner's.
public enum DesktopPolicy {
    /// Commands that reach only Helm Verify and the lane's folder. `ax` may read only Helm's panel.
    public static let commands: Set<String> = [
        "launch", "quit", "teardown", "snap", "hotkey", "key", "type", "ax panel", "press", "shot", "click", "dclick",
        "caret"
    ]

    /// Helm Verify builds, such as `com.aljan.helm.verify` and `com.aljan.helm.verify-noperm`, never the owner's Helm.
    public static func isVerifyBundleID(_ id: String) -> Bool {
        id.range(of: #"^com\.aljan\.helm\.verify([.-][A-Za-z0-9.-]+)?$"#, options: .regularExpression) != nil
    }

    /// Whether `path`, with `.` and `..` resolved, lies inside `folder`.
    public static func isInside(_ path: String, _ folder: String) -> Bool {
        URL(fileURLWithPath: path).standardizedFileURL.path
            .hasPrefix(URL(fileURLWithPath: folder).standardizedFileURL.path + "/")
    }

    /// A lane name becomes a folder the driver writes and teardown deletes, so it must stay one plain folder name.
    public static func isLaneName(_ name: String) -> Bool {
        name.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]*$"#, options: .regularExpression) != nil
    }
}
