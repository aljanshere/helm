import Foundation

/// Helm's hotkeys stay off while the Pick Color loupe is on screen. `NSColorSampler` never calls back when its
/// ColorSampler process dies, so the loupe's window, not a pending callback, says whether the loupe is up.
public struct LoupeGate: Sendable {
    /// The loupe window shows within this long of the show call, so a press before then still counts as in the loupe.
    public static let showTimeout: TimeInterval = 2

    public let shownAt: TimeInterval

    /// `shownAt` and every later `pressedAt` share the clock of `ProcessInfo.systemUptime`.
    public init(shownAt: TimeInterval) {
        self.shownAt = shownAt
    }

    public func holdsHotkeys(pressedAt: TimeInterval, loupeOnScreen: Bool) -> Bool {
        loupeOnScreen || pressedAt - shownAt < Self.showTimeout
    }
}
