/// Helm is `.accessory` unless a regular window is open. While the launcher shows over another app, it
/// stays `.accessory`, so the panel never pulls the user to a regular window's Space.
public struct PolicyTokens: Equatable, Sendable {
    public enum Policy: String, Sendable {
        case regular, accessory
    }

    private var openWindows: Set<String> = [] { didSet { settle() } }
    public var panelShows = false { didSet { settle() } }
    /// Whether Helm's menus fill the menu bar, which macOS hands over a moment after Helm resigns active.
    public var ownsMenuBar = false { didSet { settle() } }
    public private(set) var policy = Policy.accessory

    public init() {}

    public mutating func open(_ window: String) {
        openWindows.insert(window)
    }

    public mutating func close(_ window: String) {
        openWindows.remove(window)
    }

    private mutating func settle() {
        if panelShows {
            policy = .accessory
        } else if !openWindows.isEmpty {
            policy = .regular
        } else if !ownsMenuBar {
            // Dropping to `.accessory` while Helm owns the menu bar makes macOS slide the whole bar, so the drop
            // waits until another app owns the bar.
            policy = .accessory
        }
    }
}
