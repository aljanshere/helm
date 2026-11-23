import Foundation

/// Spreads each wheel tick over several whole-point steps. Every step moves a fixed share of what is left, so the
/// scroll starts fast and eases out, covering 95% of its distance in the tuning's duration. A tick against the
/// direction still moving drops what was left on that axis, so turning the wheel back answers at once.
public struct SmoothScroller: Sendable {
    /// Below this many points left on both axes, the next step moves the rest.
    static let settleDistance = 0.5

    private var remaining = ScrollDelta.zero
    /// The fraction of a point each axis owes from rounding earlier steps to whole points.
    private var carry = ScrollDelta.zero
    private var timeConstant = 0.1

    public init() {}

    public var isRunning: Bool { !remaining.isZero }

    /// Adds one tick of `delta` points. Each nonzero axis moves at least `tuning.step` points, times `gain`.
    public mutating func add(_ delta: ScrollDelta, tuning: ScrollTuning, gain: Double) {
        func distance(_ value: Double) -> Double {
            value == 0 ? 0 : (max(abs(value) * tuning.speed, tuning.step) * gain).withSign(of: value)
        }
        remaining.vertical = Self.joined(remaining.vertical, distance(delta.vertical))
        remaining.horizontal = Self.joined(remaining.horizontal, distance(delta.horizontal))
        // exp(-duration / timeConstant) = 0.05 leaves 5% after the duration.
        timeConstant = tuning.duration / log(20)
    }

    /// The whole points to post for the `elapsed` seconds since the last step, or nil once the scroll has settled.
    public mutating func step(elapsed: Double) -> ScrollDelta? {
        guard isRunning else { return nil }
        let share = 1 - exp(-elapsed / timeConstant)
        let settles = abs(remaining.vertical) < Self.settleDistance && abs(remaining.horizontal) < Self.settleDistance
        let moved = settles ? remaining : ScrollDelta(
            vertical: remaining.vertical * share, horizontal: remaining.horizontal * share
        )
        remaining = settles ? .zero : ScrollDelta(
            vertical: remaining.vertical - moved.vertical, horizontal: remaining.horizontal - moved.horizontal
        )
        let owed = ScrollDelta(
            vertical: moved.vertical + carry.vertical, horizontal: moved.horizontal + carry.horizontal
        )
        let posted = ScrollDelta(vertical: owed.vertical.rounded(), horizontal: owed.horizontal.rounded())
        carry = settles ? .zero : ScrollDelta(
            vertical: owed.vertical - posted.vertical, horizontal: owed.horizontal - posted.horizontal
        )
        return posted
    }

    public mutating func stop() {
        remaining = .zero
        carry = .zero
    }

    private static func joined(_ left: Double, _ added: Double) -> Double {
        added == 0 ? left : left * added < 0 ? added : left + added
    }
}

extension Double {
    func withSign(of other: Double) -> Double {
        other < 0 ? -abs(self) : abs(self)
    }
}
