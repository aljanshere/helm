/// Helm is `.accessory` unless a regular window is open. While the launcher shows over another app, it
/// stays `.accessory`, so the panel never pulls the user to a regular window's Space.
public struct PolicyTokens: Equatable, Sendable {
    public enum Policy: String, Sendable {
        case regular, accessory
    }

    private var openWindows: Set<String> = []
    public var panelShows = false

    public init() {}

    public mutating func open(_ window: String) {
        openWindows.insert(window)
    }

    public mutating func close(_ window: String) {
        openWindows.remove(window)
    }

    public var policy: Policy {
        openWindows.isEmpty || panelShows ? .accessory : .regular
    }
}
