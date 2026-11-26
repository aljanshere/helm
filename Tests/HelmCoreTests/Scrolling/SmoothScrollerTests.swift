import HelmCore
import Testing

struct SmoothScrollerTests {
    private let frame = 1.0 / 120

    /// Steps at 120 Hz until the scroller settles, at most `limit` steps.
    private func drain(_ scroller: inout SmoothScroller, limit: Int = 1000) -> [ScrollDelta] {
        var steps: [ScrollDelta] = []
        while steps.count < limit, let step = scroller.step(elapsed: frame) { steps.append(step) }
        return steps
    }

    private func sum(_ steps: [ScrollDelta]) -> ScrollDelta {
        steps.reduce(.zero) {
            ScrollDelta(vertical: $0.vertical + $1.vertical, horizontal: $0.horizontal + $1.horizontal)
        }
    }

    @Test func oneTickSpreadsOverSeveralWholePointStepsThatSumToItsDistance() {
        var scroller = SmoothScroller()
        scroller.add(ScrollDelta(vertical: 10, horizontal: 0), tuning: ScrollTuning(step: 1, speed: 6), gain: 1)
        let steps = drain(&scroller)
        #expect(steps.filter { $0.vertical != 0 }.count >= 10)
        #expect(abs(sum(steps).vertical - 60) <= 1)
        #expect(steps.allSatisfy { $0.vertical == $0.vertical.rounded() && $0.horizontal == 0 })
    }

    @Test func mostOfTheDistanceLandsWithinTheDuration() {
        var scroller = SmoothScroller()
        scroller.add(ScrollDelta(vertical: -100, horizontal: 0), tuning: ScrollTuning(duration: 0.3), gain: 1)
        let early = (0..<36).compactMap { _ in scroller.step(elapsed: frame) }
        #expect(sum(early).vertical <= -94)
        #expect(scroller.isRunning)
    }

    @Test func aSmallTickStillMovesTheStepDistance() {
        var scroller = SmoothScroller()
        scroller.add(ScrollDelta(vertical: 1, horizontal: 0), tuning: ScrollTuning(step: 40, speed: 1), gain: 1)
        #expect(abs(sum(drain(&scroller)).vertical - 40) <= 1)
    }

    @Test func gainMultipliesTheDistance() {
        var scroller = SmoothScroller()
        scroller.add(ScrollDelta(vertical: 0, horizontal: -20), tuning: ScrollTuning(step: 1, speed: 1), gain: 3)
        #expect(abs(sum(drain(&scroller)).horizontal + 60) <= 1)
    }

    /// A slow notch reads 10 points (one line); a fast spin reads more, past the old 40 point step.
    @Test(arguments: [10.0, 40, 60, 150])
    func aDefaultTickMovesWhatTheOldDefaultMovedWithTheSpeedUpKey(points: Double) {
        var now = SmoothScroller()
        now.add(ScrollDelta(vertical: points, horizontal: 0), tuning: ScrollTuning(), gain: 1)
        var before = SmoothScroller()
        before.add(
            ScrollDelta(vertical: points, horizontal: 0), tuning: ScrollTuning(step: 40, speed: 1),
            gain: ScrollDecision.speedUpGain
        )
        let steps = drain(&now)
        #expect(steps == drain(&before))
        #expect(sum(steps).vertical == 3 * max(points, 40))
    }

    @Test func itSettlesAndThenStepsNothing() {
        var scroller = SmoothScroller()
        scroller.add(ScrollDelta(vertical: 10, horizontal: 0), tuning: ScrollTuning(), gain: 1)
        let steps = drain(&scroller)
        #expect(steps.count < 1000)
        #expect(!scroller.isRunning)
        #expect(scroller.step(elapsed: frame) == nil)
    }

    @Test func aSecondTickDuringAScrollAddsToIt() {
        var scroller = SmoothScroller()
        let tuning = ScrollTuning(step: 1, speed: 4)
        scroller.add(ScrollDelta(vertical: 10, horizontal: 0), tuning: tuning, gain: 1)
        let first = (0..<5).compactMap { _ in scroller.step(elapsed: frame) }
        scroller.add(ScrollDelta(vertical: 10, horizontal: 0), tuning: tuning, gain: 1)
        #expect(abs(sum(first + drain(&scroller)).vertical - 80) <= 1)
    }

    @Test func aTickTheOtherWayDropsWhatWasLeft() {
        var scroller = SmoothScroller()
        let tuning = ScrollTuning(step: 1, speed: 4)
        scroller.add(ScrollDelta(vertical: 10, horizontal: 0), tuning: tuning, gain: 1)
        let first = (0..<5).compactMap { _ in scroller.step(elapsed: frame) }
        scroller.add(ScrollDelta(vertical: -10, horizontal: 0), tuning: tuning, gain: 1)
        #expect(abs(sum(drain(&scroller)).vertical + 40) <= 1)
        #expect(sum(first).vertical > 0)
    }

    @Test func stopEndsTheScroll() {
        var scroller = SmoothScroller()
        scroller.add(ScrollDelta(vertical: 10, horizontal: 0), tuning: ScrollTuning(), gain: 1)
        _ = scroller.step(elapsed: frame)
        scroller.stop()
        #expect(scroller.step(elapsed: frame) == nil)
    }

    @Test func tuningIsClampedToItsRanges() {
        let tuning = ScrollTuning(step: 0, speed: 50, duration: 5)
        #expect(tuning == ScrollTuning(step: 1, speed: 10, duration: 1))
    }
}
