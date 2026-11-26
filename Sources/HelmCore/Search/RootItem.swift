import Foundation

public struct AppRecord: Hashable, Sendable {
    public let bundleID: String?
    public let url: URL
    public let name: String
    public let displayName: String

    public init(bundleID: String?, url: URL, name: String, displayName: String) {
        self.bundleID = bundleID
        self.url = url
        self.name = name
        self.displayName = displayName
    }
}

public enum ItemKind: Sendable {
    case application(AppRecord)
    case command(CommandID)
    case quicklink(QuicklinkID)
    case windowLayout(WindowLayoutID)
    /// The inline Calculator row; its title is the expression.
    case calculator(CalcResult)
    /// The inline Translate card; its title is the text to translate.
    case translation(TranslationCard)
    /// The inline row for a query that parses as a color. It is never ranked, so it has no type priority.
    case color(ColorValue)
    /// A page of System Settings.
    case systemSetting(SystemSettingsPane)
    /// A Search Files row, or a row of root search's Files section, which never enters Results.
    case file(FileResult)
    /// A Search Snippets row, by snippet id. Snippets never enter root search.
    case snippet(String)
    /// A Search Menu Items row. Menu items never enter root search.
    case menuItem(MenuItemRecord)
    /// A Clipboard History row. Clipboard entries never enter root search.
    case clipboard(ClipboardEntry)
    /// A Switch Windows row. Windows never enter root search.
    case window(WindowRecord)
    /// A Kill Process row. Processes never enter root search.
    case process(ProcessRecord)

    public var typeLabel: String {
        switch self {
        case .application: "Application"
        case .command, .windowLayout: "Command"
        case .quicklink: "Quicklink"
        case .calculator: "Calculator"
        case .translation: "Translate"
        case .color: "Color"
        case .systemSetting: "System Setting"
        case .file, .snippet, .menuItem, .clipboard, .window: ""
        case .process(let record): record.usageLabel
        }
    }

    public var typePriority: Int {
        switch self {
        case .application: 5
        case .command, .windowLayout: 4
        case .quicklink: 3
        case .systemSetting: 2
        case .calculator, .translation, .color, .file, .snippet, .menuItem, .clipboard, .window, .process: 0
        }
    }
}

public struct RootItem: Sendable {
    public let id: ItemID
    public let title: String
    public let subtitle: String?
    public let keywords: [String]
    public let icon: IconRef
    public let kind: ItemKind
    /// The arguments of a quicklink's link or of a command; empty for other items and for a link that does not parse.
    public let arguments: [LinkTemplate.Argument]
    /// A quicklink with exactly one argument, or a command that takes the query, can be a fallback, which receives
    /// the query.
    public let takesQuery: Bool
    let foldedFields: [(field: MatchField, text: String)]
    let foldedBundleID: String?

    public init(app: AppRecord) {
        let keywords = app.name == app.displayName ? [] : [app.name]
        self.init(
            id: ItemID("app:\(app.bundleID ?? app.url.path)"), title: app.displayName, subtitle: nil,
            keywords: keywords, icon: .file(app.url), kind: .application(app), bundleID: app.bundleID
        )
    }

    public init(command: Command) {
        self.init(
            id: ItemID("cmd:\(command.id.raw)"), title: command.title, subtitle: command.subtitle,
            keywords: command.keywords, icon: command.icon, kind: .command(command.id), bundleID: nil,
            arguments: command.arguments, takesQuery: command.fallback == .takesQuery
        )
    }

    /// The id comes from the page's key, not its title, so a favorite or hotkey outlives a macOS renaming the page.
    public init(systemSetting pane: SystemSettingsPane) {
        self.init(
            id: ItemID("setting:\(pane.key)"), title: pane.title, subtitle: "System Settings",
            keywords: pane.keywords, icon: .file(pane.bundle), kind: .systemSetting(pane), bundleID: nil
        )
    }

    public init(file: FileResult) {
        self.init(
            id: ItemID("file:\(file.url.path)"), title: file.name, subtitle: file.parentPath, keywords: [],
            icon: .file(file.url), kind: .file(file), bundleID: nil
        )
    }

    /// The icon shows the content: the color, the picture, the file's icon, or a glyph on a gray tile for text,
    /// links, and emails.
    public init(clipboard entry: ClipboardEntry, imageFile: URL? = nil) {
        let glyph = { (symbol: String) in IconRef.tile(symbol: symbol, group: .content) }
        let icon: IconRef = switch entry.kind {
        case .text: glyph("doc")
        case .link: glyph("link")
        case .email: glyph("at")
        case .color: .swatch(entry.title)
        case .image: imageFile.map(IconRef.thumbnail) ?? glyph("photo")
        case .file: entry.filePath.map { .file(URL(fileURLWithPath: $0)) } ?? glyph("doc")
        }
        self.init(
            id: ItemID("clipboard:\(entry.id)"), title: entry.title, subtitle: nil, keywords: [],
            icon: entry.isPinned ? glyph("pin") : icon, kind: .clipboard(entry), bundleID: nil
        )
    }

    /// Root search matches the name only; Search Quicklinks passes the link as the subtitle.
    public init(quicklink: Quicklink, subtitle: String? = nil, icon: IconRef) {
        let arguments = LinkTemplate(lenient: quicklink.link).arguments
        self.init(
            id: quicklink.itemID, title: quicklink.name, subtitle: subtitle, keywords: [], icon: icon,
            kind: .quicklink(quicklink.id), bundleID: nil, arguments: arguments,
            takesQuery: arguments.count == 1
        )
    }

    /// The keyword, when the snippet has one, is the subtitle, so search finds a snippet by it too.
    public init(snippet: Snippet) {
        self.init(
            id: ItemID("snippet:\(snippet.id)"), title: snippet.name, subtitle: snippet.keyword, keywords: [],
            icon: .symbol("text.quote"), kind: .snippet(snippet.id), bundleID: nil
        )
    }

    /// The id is the path, so a row keeps its selection when the menu bar is walked again. `occurrence` counts the
    /// earlier items with the same path, such as two windows with one title.
    public init(menuItem: MenuItemRecord, occurrence: Int, icon: IconRef) {
        self.init(
            id: ItemID("menu:\(occurrence):\(menuItem.displayPath)"), title: menuItem.displayPath, subtitle: nil,
            keywords: [], icon: icon, kind: .menuItem(menuItem), bundleID: nil
        )
    }

    /// The app name is the subtitle, so search finds a window by its app too.
    public init(window: WindowRecord, icon: IconRef) {
        self.init(
            id: ItemID("window:\(window.windowNumber)"), title: window.title, subtitle: window.appName, keywords: [],
            icon: icon, kind: .window(window), bundleID: nil
        )
    }

    /// The subtitle holds the pid and the enclosing app of a helper, so search finds a process by either.
    public init(process: ProcessRecord) {
        let subtitle = ["PID \(process.pid)", process.parentAppName].compactMap(\.self).joined(separator: " · ")
        let icon: IconRef = (process.appURL ?? process.path.map(URL.init(fileURLWithPath:))).map(IconRef.file)
            ?? .symbol("gearshape")
        self.init(
            id: ItemID("process:\(process.pid)"), title: process.name, subtitle: subtitle, keywords: [], icon: icon,
            kind: .process(process), bundleID: nil
        )
    }

    public init(layout: WindowLayout) {
        self.init(
            id: layout.itemID, title: layout.name, subtitle: "Window Layout", keywords: [],
            icon: .tile(symbol: "rectangle.3.group", group: .windows), kind: .windowLayout(layout.id), bundleID: nil
        )
    }

    public init(expression: String, result: CalcResult) {
        self.init(
            id: ItemID("calculator"), title: expression, subtitle: nil, keywords: [],
            icon: .symbol("plus.forwardslash.minus"), kind: .calculator(result), bundleID: nil
        )
    }

    /// The one Translate card's id, whatever its query.
    public static let translationID = ItemID("translate")

    public init(translation card: TranslationCard) {
        self.init(
            id: Self.translationID, title: card.query.text, subtitle: nil, keywords: [],
            icon: .symbol("translate"), kind: .translation(card), bundleID: nil
        )
    }

    public init(color: ColorValue) {
        self.init(
            id: ItemID("color:\(color.hex)"), title: color.hex, subtitle: nil, keywords: [],
            icon: .symbol("paintpalette"), kind: .color(color), bundleID: nil
        )
    }

    private init(
        id: ItemID, title: String, subtitle: String?, keywords: [String], icon: IconRef, kind: ItemKind,
        bundleID: String?, arguments: [LinkTemplate.Argument] = [], takesQuery: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.keywords = keywords
        self.icon = icon
        self.kind = kind
        self.arguments = arguments
        self.takesQuery = takesQuery
        var fields: [(MatchField, String)] = [(.title, title)]
        if let subtitle, subtitle != title { fields.append((.subtitle, subtitle)) }
        fields += keywords.map { (.keyword, $0) }
        foldedFields = fields.map { ($0, Matcher.fold($1)) }
        foldedBundleID = bundleID.map(Matcher.fold)
    }
}
