import CoreGraphics
import Darwin

/// An open window of another app, as Accessibility reports it.
public struct WindowRecord: Hashable, Sendable {
    public let pid: pid_t
    public let windowNumber: CGWindowID
    public let title: String
    public let appName: String
    public let isMinimized: Bool
    /// The app is hidden with ⌘H, so the window is off screen until the app shows again.
    public let isAppHidden: Bool

    public init(
        pid: pid_t, windowNumber: CGWindowID, title: String, appName: String, isMinimized: Bool,
        isAppHidden: Bool
    ) {
        self.pid = pid
        self.windowNumber = windowNumber
        self.title = title
        self.appName = appName
        self.isMinimized = isMinimized
        self.isAppHidden = isAppHidden
    }

    /// Off screen on purpose: minimized, or in a hidden app.
    var isPutAway: Bool { isMinimized || isAppHidden }
}

public enum WindowOrdering {
    /// `frontToBack` is the on-screen layer-0 window numbers, front first. A window missing from it that is not put
    /// away sits on another Space, so it is left out. Minimized windows and hidden apps' windows follow in their
    /// given order.
    public static func ordered(
        _ windows: [WindowRecord], frontToBack: [CGWindowID], excluding ownPID: pid_t
    ) -> [WindowRecord] {
        let rank = Dictionary(frontToBack.enumerated().map { ($1, $0) }) { first, _ in first }
        let others = windows.filter { $0.pid != ownPID }
        let visible = others.filter { !$0.isPutAway }
            .compactMap { window in rank[window.windowNumber].map { (window, $0) } }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
        return visible + others.filter(\.isPutAway)
    }
}
