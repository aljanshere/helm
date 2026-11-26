/// The desktop test build runs on a real Mac beside its owner's apps, files, and clipboard, so it runs only actions
/// whose whole effect stays inside Helm. This allowlist is the one place that decides; anything it does not name is
/// refused, so a new action starts refused.
public enum DesktopTestBuild {
    /// The Info.plist key; `build-app.sh` sets it to YES only for the `com.aljan.helm.verify-desktop` build.
    public static let infoKey = "HelmDesktopTestBuild"
    public static let refusal = "Disabled in desktop test build"

    /// Commands that only show Helm's own screens and forms, whose rows pass this allowlist again.
    static let commands: Set<CommandID> = [
        CommandID("helm.search-quicklinks"), CommandID("helm.create-quicklink"),
        CommandID("helm.search-snippets"), CommandID("helm.create-snippet"),
        CommandID("helm.reset-panel-position")
    ]
    /// Actions that change only Helm's own data folder.
    static let preferenceActions: Set<String> = [
        "toggleFavorite", "moveFavoriteUp", "moveFavoriteDown", "configure", "setAlias", "resetRanking", "disable"
    ]
    static let quicklinkActions: Set<String> = ["edit", "duplicate", "delete"]

    /// `action` is an action id, such as `open` for ↵ on a command; Tab's Quick AI and Settings come as `open` on
    /// their commands.
    public static func allows(_ action: String, on kind: ItemKind) -> Bool {
        switch kind {
        case .command(let command) where action == "open": commands.contains(command)
        case .quicklink where quicklinkActions.contains(action): true
        case .command, .application, .systemSetting, .quicklink: preferenceActions.contains(action)
        case .calculator, .translation, .color, .file, .snippet, .menuItem, .clipboard, .window, .windowLayout,
             .process: false
        }
    }
}
