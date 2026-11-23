/// Distances on the two scroll axes, positive when the content moves down or right as a wheel's raw value reads.
public struct ScrollDelta: Hashable, Sendable {
    public var vertical: Double
    public var horizontal: Double

    public init(vertical: Double, horizontal: Double) {
        self.vertical = vertical
        self.horizontal = horizontal
    }

    public static let zero = ScrollDelta(vertical: 0, horizontal: 0)

    public var isZero: Bool { vertical == 0 && horizontal == 0 }
}

/// Where a scroll event comes from. A trackpad, a Magic Mouse, and a remote desktop that already smoothed its
/// scrolling all send phases or continuous deltas; only a notched mouse wheel sends neither.
public enum ScrollSource: Sendable {
    case wheel, continuous

    public init(scrollPhase: Int64, momentumPhase: Int64, isContinuous: Bool) {
        self = scrollPhase == 0 && momentumPhase == 0 && !isContinuous ? .wheel : .continuous
    }
}

public enum ScrollAxis: Sendable {
    case vertical, horizontal
}

/// Where one wheel's delta goes: the axis it scrolls, its sign, and whether the smoother takes it.
public struct ScrollRoute: Hashable, Sendable {
    public let axis: ScrollAxis
    public let sign: Double
    public let isSmoothed: Bool
}

/// What happens to one scroll event, read off the source, the held modifiers, the keys, and the profile.
public struct ScrollDecision: Hashable, Sendable {
    /// The speed-up key multiplies the smoothed distance by this.
    public static let speedUpGain = 3.0

    public let vertical: ScrollRoute
    public let horizontal: ScrollRoute
    public let gain: Double

    public static let untouched = ScrollDecision(
        vertical: ScrollRoute(axis: .vertical, sign: 1, isSmoothed: false),
        horizontal: ScrollRoute(axis: .horizontal, sign: 1, isSmoothed: false),
        gain: 1
    )

    public init(source: ScrollSource, held: Modifiers, keys: ScrollKeys, profile: ScrollProfile) {
        guard source == .wheel else {
            self = .untouched
            return
        }
        func isHeld(_ key: Modifiers?) -> Bool { key.map { !$0.isEmpty && held.contains($0) } ?? false }
        let swaps = isHeld(keys.horizontal)
        let smooths = !isHeld(keys.noSmoothing)
        vertical = ScrollRoute(
            axis: swaps ? .horizontal : .vertical, sign: profile.reverse.vertical ? -1 : 1,
            isSmoothed: smooths && profile.smooth.vertical
        )
        horizontal = ScrollRoute(
            axis: swaps ? .vertical : .horizontal, sign: profile.reverse.horizontal ? -1 : 1,
            isSmoothed: smooths && profile.smooth.horizontal
        )
        gain = isHeld(keys.speedUp) ? Self.speedUpGain : 1
    }

    private init(vertical: ScrollRoute, horizontal: ScrollRoute, gain: Double) {
        self.vertical = vertical
        self.horizontal = horizontal
        self.gain = gain
    }

    /// The event's deltas after reverse and swap, split into what the event keeps and what the smoother takes.
    /// Apply it to each of the event's delta fields (lines, points, fixed point); the smoother takes the points.
    public func split(_ delta: ScrollDelta) -> (passed: ScrollDelta, smoothed: ScrollDelta) {
        var passed = ScrollDelta.zero
        var smoothed = ScrollDelta.zero
        for (route, value) in [(vertical, delta.vertical), (horizontal, delta.horizontal)] where value != 0 {
            let signed = route.sign * value
            switch (route.isSmoothed, route.axis) {
            case (true, .vertical): smoothed.vertical += signed
            case (true, .horizontal): smoothed.horizontal += signed
            case (false, .vertical): passed.vertical += signed
            case (false, .horizontal): passed.horizontal += signed
            }
        }
        return (passed, smoothed)
    }
}
