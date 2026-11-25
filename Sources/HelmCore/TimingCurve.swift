import CoreGraphics

/// A cubic Bézier timing curve from (0, 0) to (1, 1) through two control points, as Core Animation draws one.
public struct TimingCurve: Equatable, Sendable {
    public let first: CGPoint
    public let second: CGPoint

    public init(first: CGPoint, second: CGPoint) {
        self.first = first
        self.second = second
    }

    /// The progress at time fraction `time`, clamped to 0...1. With both control points' x in 0...1 the curve's x
    /// only grows, so a bisection on the curve parameter finds the point at that time.
    public func progress(at time: Double) -> Double {
        let time = min(max(time, 0), 1)
        var low = 0.0, high = 1.0
        for _ in 0..<40 {
            let mid = (low + high) / 2
            if Self.bezier(mid, first.x, second.x) < time { low = mid } else { high = mid }
        }
        return Self.bezier((low + high) / 2, first.y, second.y)
    }

    private static func bezier(_ param: Double, _ one: Double, _ two: Double) -> Double {
        let rest = 1 - param
        return 3 * rest * rest * param * one + 3 * rest * param * param * two + param * param * param
    }
}
