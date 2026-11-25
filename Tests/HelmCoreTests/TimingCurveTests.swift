import CoreGraphics
import HelmCore
import Testing

struct TimingCurveTests {
    private let easeOut = TimingCurve(first: CGPoint(x: 0, y: 0), second: CGPoint(x: 0.58, y: 1))

    @Test func itStartsAtZeroAndEndsAtOne() {
        #expect(abs(easeOut.progress(at: 0)) < 1e-9)
        #expect(abs(easeOut.progress(at: 1) - 1) < 1e-9)
    }

    @Test func timeOutsideTheCurveIsClamped() {
        #expect(abs(easeOut.progress(at: -0.5)) < 1e-9)
        #expect(abs(easeOut.progress(at: 2) - 1) < 1e-9)
    }

    @Test func aStraightCurveIsLinear() {
        let linear = TimingCurve(first: CGPoint(x: 0, y: 0), second: CGPoint(x: 1, y: 1))
        for time in [0.1, 0.25, 0.5, 0.9] { #expect(abs(linear.progress(at: time) - time) < 1e-6) }
    }

    @Test func easeOutRunsAheadOfTime() {
        #expect(abs(easeOut.progress(at: 0.05 / 0.12) - 0.5907) < 1e-3)
    }
}
