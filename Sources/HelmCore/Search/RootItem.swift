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
    /// The inline Calculator row; its title is the expression.
    case calculator(CalcResult)
    /// The inline row for a query that parses as a color. It is never ranked, so it has no type priority.
    case color(ColorValue)

    public var typeLabel: String {
        switch self {
        case .application: "Application"
        case .command: "Command"
        case .quicklink: "Quicklink"
        case .calculator: "Calculator"
        case .color: "Color"
        }
    }

    public var typePriority: Int {
        switch self {
        case .application: 5
        case .command: 4
        case .quicklink: 3
        case .calculator, .color: 0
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
    /// The arguments of a quicklink's link; empty for other items and for a link that does not parse.
    public let arguments: [LinkTemplate.Argument]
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
            keywords: command.keywords, icon: command.icon, kind: .command(command.id), bundleID: nil
        )
    }

    /// Root search matches the name only; Search Quicklinks passes the link as the subtitle.
    public init(quicklink: Quicklink, subtitle: String? = nil, icon: IconRef) {
        self.init(
            id: quicklink.itemID, title: quicklink.name, subtitle: subtitle, keywords: [], icon: icon,
            kind: .quicklink(quicklink.id), bundleID: nil,
            arguments: LinkTemplate(lenient: quicklink.link).arguments
        )
    }

    public init(expression: String, result: CalcResult) {
        self.init(
            id: ItemID("calculator"), title: expression, subtitle: nil, keywords: [],
            icon: .symbol("plus.forwardslash.minus"), kind: .calculator(result), bundleID: nil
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
        bundleID: String?, arguments: [LinkTemplate.Argument] = []
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.keywords = keywords
        self.icon = icon
        self.kind = kind
        self.arguments = arguments
        var fields: [(MatchField, String)] = [(.title, title)]
        if let subtitle, subtitle != title { fields.append((.subtitle, subtitle)) }
        fields += keywords.map { (.keyword, $0) }
        foldedFields = fields.map { ($0, Matcher.fold($1)) }
        foldedBundleID = bundleID.map(Matcher.fold)
    }

    /// A quicklink with exactly one argument can be a fallback, which receives the query as that argument.
    public var takesQuery: Bool { arguments.count == 1 }
}
