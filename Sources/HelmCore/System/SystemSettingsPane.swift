import Foundation

/// One page of System Settings, read from the settings extension that draws it.
public struct SystemSettingsPane: Hashable, Sendable {
    /// The extension's bundle identifier, which the `x-apple.systempreferences` URL opens.
    public let id: String
    /// Unique per page and kept across macOS releases: the id, plus the sidebar key when one extension draws two
    /// pages, such as Battery and Energy.
    public let key: String
    public let title: String
    public let keywords: [String]
    /// The extension bundle, whose icon is the page's sidebar icon.
    public let bundle: URL

    public init(id: String, key: String? = nil, title: String, keywords: [String] = [], bundle: URL) {
        self.id = id
        self.key = key ?? id
        self.title = title
        self.keywords = keywords
        self.bundle = bundle
    }

    /// A scene opens through the anchor of its page's extension, because `<bundle id>:<scene>` opens General. Anchors
    /// are case-sensitive, and Apple Account spells its iCloud scene's anchor `iCloud`.
    private static let sceneAnchors = ["icloud": "iCloud"]

    public var url: URL {
        let parts = id.split(separator: ":", maxSplits: 1).map(String.init)
        let target = parts.count == 2 ? "\(parts[0])?\(Self.sceneAnchors[parts[1]] ?? parts[1])" : id
        // swiftlint:disable:next force_unwrapping
        return URL(string: "x-apple.systempreferences:\(target)")!
    }
}

/// Lists the System Settings pages of the running macOS from its settings extensions, so a new macOS brings its own
/// pages and names. A page that hosts others, such as General, lists its hosted pages as extensions of their own.
public enum SystemSettingsCatalog {
    public static let extensionsFolder = URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions")
    static let extensionPoint = "com.apple.Settings.extension.ui"
    /// Extensions that draw no page of their own under their name, such as the setup reminders above the sidebar.
    static let hidden: Set = ["com.apple.FollowUpSettings.FollowUpSettingsExtension"]

    public static func panes(in folder: URL = extensionsFolder) -> [SystemSettingsPane] {
        let entries = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let bundles = entries.flatMap { entry -> [URL] in
            switch entry.pathExtension {
            case "appex": [entry]
            // A list file points at extensions that live elsewhere, such as Passwords in the app cryptex.
            case "appexlist": listedBundles(in: entry)
            default: []
            }
        }
        var seen = Set<String>()
        return bundles.flatMap(panes(of:)).filter { seen.insert($0.key).inserted }
    }

    private static func listedBundles(in list: URL) -> [URL] {
        guard let data = try? Data(contentsOf: list),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let paths = plist["AppExtensions"] as? [String: Any]
        else { return [] }
        return paths.keys.sorted().map { URL(fileURLWithPath: $0) }
    }

    /// One pane per sidebar name, so Battery and Energy, which one extension draws by power source, both show.
    private static func panes(of url: URL) -> [SystemSettingsPane] {
        guard let bundle = Bundle(url: url), let info = bundle.infoDictionary, let id = bundle.bundleIdentifier,
              !hidden.contains(id), let extensionInfo = info["EXAppExtensionAttributes"] as? [String: Any],
              extensionInfo["EXExtensionPointIdentifier"] as? String == extensionPoint,
              let settings = extensionInfo["SettingsExtensionAttributes"] as? [String: Any],
              settings["allowsXAppleSystemPreferencesURLScheme"] as? Bool == true
        else { return [] }
        let representations = settings["representations"] as? [[String: Any]] ?? []
        // A page that a hidden default turns on, such as Game Controllers, would open nothing on most Macs.
        guard !representations.contains(where: { $0["values_from_preferences"] != nil }) else { return [] }
        let localize = { (key: String) in bundle.localizedString(forKey: key, value: key, table: nil) }
        // Each title keeps the key it was read from, which stays the same when a macOS renames the page.
        let sidebarNames = representations.compactMap { $0["sidebar-name"] as? String }
            .map { (key: "\(id)#\($0)", title: localize($0)) }
        let localized = bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String
        let displayName = (localized ?? info["CFBundleDisplayName"] as? String).map { (key: id, title: $0) }
        let titles = sidebarNames.isEmpty ? [displayName].compactMap { $0 } : sidebarNames
        let altName = settings["alt_name"] as? String
        // A page shown only under a device's own name, such as Headphones, has no title of its own.
        let pages = titles.filter { !$0.title.hasSuffix("Extension") }.map { key, title in
            // "Wi‑Fi" is spelled with a non-breaking hyphen, which a typed "-" would not match.
            let keywords = [altName, title.replacingOccurrences(of: "\u{2011}", with: "-")]
                .compactMap { $0 }.filter { $0 != title }
            return SystemSettingsPane(id: id, key: key, title: title, keywords: keywords, bundle: url)
        }
        // A scene is a sidebar page that another page's extension draws, such as iCloud in Apple Account.
        let scenes = (settings["scenes"] as? [String: [String: Any]] ?? [:]).sorted { $0.key < $1.key }
            .compactMap { key, scene in
                (scene["label"] as? String).map {
                    SystemSettingsPane(id: "\(id):\(key)", key: "\(id):\(key)", title: localize($0), bundle: url)
                }
            }
        return pages + scenes
    }
}
