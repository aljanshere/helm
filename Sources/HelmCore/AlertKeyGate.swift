import Foundation

/// Only a key press that starts after a confirmation alert shows may answer it, so the held ↵ that opened the alert
/// never presses its button through key repeat.
public struct AlertKeyGate: Sendable {
    public let shownAt: TimeInterval

    /// `shownAt` and every later `pressedAt` share the clock of `NSEvent.timestamp` (system uptime).
    public init(shownAt: TimeInterval) {
        self.shownAt = shownAt
    }

    /// A confirm alert also ignores keys for its first 250 ms, so the second ↵ of a quick double press that opened it
    /// never confirms it.
    public static func confirm(shownAt: TimeInterval) -> AlertKeyGate {
        AlertKeyGate(shownAt: shownAt + 0.25)
    }

    public func admits(pressedAt: TimeInterval, isRepeat: Bool) -> Bool {
        !isRepeat && pressedAt >= shownAt
    }
}
