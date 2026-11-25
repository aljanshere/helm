import CoreGraphics

/// The Window Management settings a command's frame follows.
public struct WindowSettings: Equatable, Sendable {
    /// Points between two tiled windows; each window gives half of it.
    public var windowGap: CGFloat
    /// Points between a tiled window and the edge of the visible frame.
    public var screenGap: CGFloat
    public var cycling: WindowCycling

    public init(windowGap: CGFloat = 0, screenGap: CGFloat = 0, cycling: WindowCycling = .none) {
        self.windowGap = windowGap
        self.screenGap = screenGap
        self.cycling = cycling
    }

    public static let gapChoices = [0, 8, 16, 32, 64, 128]

    public static func gapTitle(_ points: Int) -> String {
        ["None", "Tiny", "Small", "Medium", "Large", "Extra Large"][gapChoices.firstIndex(of: points) ?? 0]
    }
}

/// What a half command does when the window already has its frame.
public enum WindowCycling: String, CaseIterable, Sendable {
    case none
    /// Half, then two thirds, then one third, then half again.
    case sizes
    /// Left Half moves the window to the right half of the display on the left, and Right Half to the left half of
    /// the display on the right. On the last display in that direction the press does nothing.
    case displays

    public var title: String {
        switch self {
        case .none: "None"
        case .sizes: "Cycle ½, ⅔, and ⅓"
        case .displays: "Move to the next display"
        }
    }
}

extension SettingKey where Value == Int {
    public static var windowGap: Self { gap(named: "window_gap") }
    public static var screenGap: Self { gap(named: "screen_gap") }

    private static func gap(named name: String) -> Self {
        Self(
            name: name, defaultValue: 0,
            parse: { Int($0).flatMap { WindowSettings.gapChoices.contains($0) ? $0 : nil } }, format: { String($0) }
        )
    }
}

extension SettingKey where Value == WindowCycling {
    public static var windowCycling: Self {
        Self(
            name: "window_cycling", defaultValue: .displays, parse: { WindowCycling(rawValue: $0) }, format: \.rawValue
        )
    }
}
