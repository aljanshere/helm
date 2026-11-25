/// A page of the Settings window, in sidebar order: Helm's own pages, then one page per feature. Root search lists
/// **Settings** and one command per page, each opening the window at its page.
public enum SettingsPage: String, CaseIterable, Sendable {
    case general, theme, commands, hyperKey = "hyper-key", mouseScrolling = "mouse-scrolling", permissions
    case aiChat = "ai", clipboard, snippets, windowManagement = "window-management"

    public static let openID = CommandID("helm.settings")

    /// The page titles end in "Settings", so a query such as "ai" or "clipboard" keeps the feature's own command
    /// on top as an exact title match.
    public static let table = [
        Command(id: openID, title: "Settings", subtitle: "Helm", icon: general.icon, keywords: ["preferences"])
    ] + allCases.map { page in
        Command(
            id: page.id, title: "\(page.title) Settings", subtitle: "Helm", icon: page.icon,
            keywords: page.keywords
        )
    }

    public init?(_ id: CommandID) {
        guard let page = Self.allCases.first(where: { $0.id == id }) else { return nil }
        self = page
    }

    public var id: CommandID { CommandID("helm.settings.\(rawValue)") }

    public var title: String {
        switch self {
        case .general: "General"
        case .theme: "Theme"
        case .commands: "Commands"
        case .hyperKey: "Hyper Key"
        case .mouseScrolling: "Mouse Scrolling"
        case .permissions: "Permissions"
        case .aiChat: "AI"
        case .clipboard: "Clipboard History"
        case .snippets: "Snippets"
        case .windowManagement: "Window Management"
        }
    }

    /// The page's tile, shared by its sidebar row and its root search command. Helm's own pages are gray, and each
    /// feature page has its feature's color.
    public var icon: IconRef {
        switch self {
        case .general: .tile(symbol: "gearshape", group: .helm)
        case .theme: .tile(symbol: "paintbrush.fill", group: .helm)
        case .commands: .tile(symbol: "command", group: .helm)
        case .hyperKey: .tile(symbol: "keyboard.fill", group: .helm)
        case .mouseScrolling: .tile(symbol: "computermouse.fill", group: .helm)
        case .permissions: .tile(symbol: "hand.raised.fill", group: .helm)
        case .aiChat: .tile(symbol: "sparkles", group: .aiChat)
        case .clipboard: .tile(symbol: "doc.on.clipboard.fill", group: .clipboard)
        case .snippets: .tile(symbol: "text.quote", group: .snippets)
        case .windowManagement: .tile(symbol: "macwindow", group: .windows)
        }
    }

    /// The settings on the page, so the sidebar search finds the page by any of them.
    public var keywords: [String] {
        switch self {
        case .general: ["hotkey", "launch at login", "menu bar icon", "pop to root", "window mode", "compact"]
        case .theme: ["glass", "appearance", "dark mode", "light mode", "accent color"]
        case .commands: ["alias", "hotkey", "enabled", "fallback"]
        case .hyperKey: ["caps lock", "include shift"]
        case .mouseScrolling: ["smooth scrolling", "reverse", "wheel", "step", "speed", "duration", "modifier keys"]
        case .permissions: ["accessibility"]
        case .aiChat: ["provider", "api key", "models", "base url"]
        case .clipboard: ["keep history", "secrets", "ignored applications", "pasteboard access"]
        case .snippets: ["expand keywords"]
        case .windowManagement: ["window gap", "screen gap", "cycling"]
        }
    }

    public var isFeature: Bool {
        switch self {
        case .general, .theme, .commands, .hyperKey, .mouseScrolling, .permissions: false
        case .aiChat, .clipboard, .snippets, .windowManagement: true
        }
    }

    /// The sidebar search: a page whose title or a setting on it contains every typed word.
    public static func matching(_ text: String) -> [Self] {
        let words = text.split(separator: " ").map(String.init)
        return allCases.filter { page in
            let fields = [page.title] + page.keywords
            return words.allSatisfy { word in fields.contains { $0.localizedStandardContains(word) } }
        }
    }
}

/// The Settings window's back and forward history, as in a browser.
public struct SettingsHistory: Equatable, Sendable {
    private var pages: [SettingsPage]
    private var index = 0

    public init(_ page: SettingsPage = .general) {
        pages = [page]
    }

    public var current: SettingsPage { pages[index] }
    public var canGoBack: Bool { index > 0 }
    public var canGoForward: Bool { index < pages.count - 1 }

    /// Showing a page drops the forward pages.
    public mutating func show(_ page: SettingsPage) {
        guard page != current else { return }
        pages = Array(pages[...index]) + [page]
        index += 1
    }

    public mutating func goBack() {
        if canGoBack { index -= 1 }
    }

    public mutating func goForward() {
        if canGoForward { index += 1 }
    }
}
