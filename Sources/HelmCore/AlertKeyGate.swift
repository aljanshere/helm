import Foundation

/// Only a key press that starts after a confirmation alert shows may answer it, so the held ↵ that opened the alert
/// never presses its button through key repeat.
public struct AlertKeyGate: Sendable {
    public let shownAt: TimeInterval

    /// `shownAt` and every later `pressedAt` share the clock of `NSEvent.timestamp` (system uptime).
    public init(shownAt: TimeInterval) {
        self.shownAt = shownAt
    }

    public func admits(pressedAt: TimeInterval, isRepeat: Bool) -> Bool {
        !isRepeat && pressedAt >= shownAt
    }
}
