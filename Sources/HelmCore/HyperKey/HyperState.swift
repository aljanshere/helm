import Foundation

/// The Hyper key while Caps Lock is mapped to F18. The event tap swallows F18 itself and feeds every event here.
public enum HyperState: Equatable, Sendable {
    case released
    case held(since: Date, usedWithKey: Bool)

    public static let initial = HyperState.released
    /// A press and release with no other key toggles Caps Lock only when shorter than this,
    /// so holding Hyper and giving up does not flip Caps Lock.
    public static let quickPressLimit: TimeInterval = 1
}

public enum HyperEvent: Equatable, Sendable {
    /// F18 down, including its key repeats.
    case hyperDown(at: Date)
    case hyperUp(at: Date)
    case otherKeyDown
    case otherKeyUp
    /// The tap was re-enabled after a timeout or missed F18 up, so the held state can no longer be trusted.
    case reset
}

public struct HyperOutput: Equatable, Sendable {
    public let addedModifiers: Modifiers
    public let togglesCapsLock: Bool

    public init(addedModifiers: Modifiers = [], togglesCapsLock: Bool = false) {
        self.addedModifiers = addedModifiers
        self.togglesCapsLock = togglesCapsLock
    }
}

extension HyperState {
    public func reduce(_ event: HyperEvent, includeShift: Bool) -> (HyperState, HyperOutput) {
        let hyper: Modifiers = includeShift ? [.ctrl, .opt, .cmd, .shift] : [.ctrl, .opt, .cmd]
        switch (self, event) {
        case (_, .reset):
            return (.initial, HyperOutput())
        case (.released, .hyperDown(let now)):
            return (.held(since: now, usedWithKey: false), HyperOutput())
        case (.held, .hyperDown):
            return (self, HyperOutput())
        case (.held(let since, let usedWithKey), .hyperUp(let now)):
            let quick = !usedWithKey && now.timeIntervalSince(since) < Self.quickPressLimit
            return (.released, HyperOutput(togglesCapsLock: quick))
        case (.held(let since, _), .otherKeyDown):
            return (.held(since: since, usedWithKey: true), HyperOutput(addedModifiers: hyper))
        case (.held, .otherKeyUp):
            return (self, HyperOutput(addedModifiers: hyper))
        case (.released, _):
            return (self, HyperOutput())
        }
    }
}
