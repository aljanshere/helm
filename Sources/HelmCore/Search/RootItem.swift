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

    public var typeLabel: String {
        switch self {
        case .application: "Application"
        case .command: "Command"
        }
    }

    public var typePriority: Int {
        switch self {
        case .application: 5
        case .command: 4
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
    /// Folded once here, not per keystroke, because FuzzyMatch folds only ASCII and Latin-1 letters (not Ş or İ).
    let searchFields: [(field: MatchField, text: String)]
    let searchBundleID: String?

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

    private init(
        id: ItemID, title: String, subtitle: String?, keywords: [String], icon: IconRef, kind: ItemKind,
        bundleID: String?
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.keywords = keywords
        self.icon = icon
        self.kind = kind
        var fields: [(MatchField, String)] = [(.title, title)]
        if let subtitle, subtitle != title { fields.append((.subtitle, subtitle)) }
        fields += keywords.map { (.keyword, $0) }
        searchFields = fields.map { ($0, Matcher.fold($1)) }
        searchBundleID = bundleID.map(Matcher.fold)
    }
}
