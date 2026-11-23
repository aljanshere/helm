/// The root commands that flip smoothing or reverse for both wheels of the global profile. Turning one on also turns
/// mouse scrolling on.
public enum ScrollToggle: String, CaseIterable, Sendable {
    case smooth = "toggle-smooth-scrolling"
    case reverse = "toggle-reverse-scrolling"

    public static let table = allCases.map { toggle in
        Command(
            id: toggle.id, title: toggle.title, subtitle: "Helm", icon: .tile(symbol: toggle.symbol, group: .helm),
            keywords: ["mouse", "wheel"]
        )
    }

    public init?(_ id: CommandID) {
        guard let toggle = Self.allCases.first(where: { $0.id == id }) else { return nil }
        self = toggle
    }

    public var id: CommandID { CommandID("helm.\(rawValue)") }

    public var title: String {
        switch self {
        case .smooth: "Toggle Smooth Scrolling"
        case .reverse: "Toggle Reverse Scrolling"
        }
    }

    private var symbol: String {
        switch self {
        case .smooth: "computermouse.fill"
        case .reverse: "arrow.up.arrow.down"
        }
    }

    private var flags: WritableKeyPath<ScrollProfile, AxisFlags> {
        switch self {
        case .smooth: \.smooth
        case .reverse: \.reverse
        }
    }

    public func isOn(in settings: ScrollSettings) -> Bool {
        settings.isEnabled && settings.profile[keyPath: flags].isAnyOn
    }

    public func toggled(_ settings: ScrollSettings) -> ScrollSettings {
        var next = settings
        let turnsOn = !isOn(in: settings)
        next.profile[keyPath: flags] = turnsOn ? .both : .none
        if turnsOn { next.isEnabled = true }
        return next
    }

    /// The HUD text after the toggle, such as "Smooth Scrolling On".
    public func message(_ settings: ScrollSettings) -> String {
        let name = self == .smooth ? "Smooth Scrolling" : "Reverse Scrolling"
        return "\(name) \(isOn(in: settings) ? "On" : "Off")"
    }
}
