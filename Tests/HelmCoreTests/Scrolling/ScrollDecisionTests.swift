import HelmCore
import Testing

struct ScrollDecisionTests {
    private let keys = ScrollKeys()
    private let tick = ScrollDelta(vertical: 10, horizontal: 0)

    private func split(
        _ delta: ScrollDelta, source: ScrollSource = .wheel, held: Modifiers = [],
        profile: ScrollProfile = ScrollProfile()
    ) -> (passed: ScrollDelta, smoothed: ScrollDelta) {
        ScrollDecision(source: source, held: held, keys: keys, profile: profile).split(delta)
    }

    @Test func aNotchedWheelSendsNoPhaseAndNoContinuousFlag() {
        #expect(ScrollSource(scrollPhase: 0, momentumPhase: 0, isContinuous: false) == .wheel)
    }

    @Test(arguments: [(1, 0, true), (0, 1, false), (0, 0, true), (4, 0, false)])
    func aTrackpadMagicMouseOrRemoteSmoothedScrollIsContinuous(scroll: Int64, momentum: Int64, continuous: Bool) {
        #expect(ScrollSource(scrollPhase: scroll, momentumPhase: momentum, isContinuous: continuous) == .continuous)
    }

    @Test func aContinuousScrollPassesUntouchedEvenWithReverseOn() {
        let profile = ScrollProfile(reverse: .both)
        let result = split(ScrollDelta(vertical: 3, horizontal: -2), source: .continuous, profile: profile)
        #expect(result.passed == ScrollDelta(vertical: 3, horizontal: -2))
        #expect(result.smoothed == .zero)
    }

    @Test func aWheelTickGoesToTheSmootherByDefault() {
        #expect(split(tick).passed == .zero)
        #expect(split(tick).smoothed == tick)
    }

    @Test func reverseFlipsOnlyTheChosenAxis() {
        let profile = ScrollProfile(smooth: .none, reverse: AxisFlags(vertical: true, horizontal: false))
        #expect(split(ScrollDelta(vertical: 10, horizontal: 4), profile: profile).passed
            == ScrollDelta(vertical: -10, horizontal: 4))
    }

    @Test func smoothingOffOnOneAxisPassesThatAxis() {
        let profile = ScrollProfile(smooth: AxisFlags(vertical: true, horizontal: false))
        let result = split(ScrollDelta(vertical: 10, horizontal: 4), profile: profile)
        #expect(result.smoothed == ScrollDelta(vertical: 10, horizontal: 0))
        #expect(result.passed == ScrollDelta(vertical: 0, horizontal: 4))
    }

    @Test func theNoSmoothingKeyPassesTheTickButKeepsReverse() {
        let profile = ScrollProfile(reverse: .both)
        let result = split(tick, held: [.cmd], profile: profile)
        #expect(result.passed == ScrollDelta(vertical: -10, horizontal: 0))
        #expect(result.smoothed == .zero)
    }

    @Test func theHorizontalKeyTurnsTheVerticalWheelSidewaysWithItsOwnReverse() {
        let profile = ScrollProfile(reverse: AxisFlags(vertical: true, horizontal: false))
        let result = split(tick, held: [.shift], profile: profile)
        #expect(result.smoothed == ScrollDelta(vertical: 0, horizontal: -10))
    }

    @Test func theSpeedUpKeyRaisesTheGain() {
        let decision = ScrollDecision(source: .wheel, held: [.opt, .ctrl], keys: keys, profile: ScrollProfile())
        #expect(decision.gain == ScrollDecision.speedUpGain)
        #expect(ScrollDecision(source: .wheel, held: [], keys: keys, profile: ScrollProfile()).gain == 1)
    }

    @Test func aKeySetToNoneNeverFires() {
        let noKeys = ScrollKeys(speedUp: nil, noSmoothing: nil, horizontal: nil)
        let decision = ScrollDecision(
            source: .wheel, held: [.opt, .cmd, .shift], keys: noKeys, profile: ScrollProfile()
        )
        #expect(decision.gain == 1)
        #expect(decision.split(tick).smoothed == tick)
    }

    @Test func perAppRuleWinsAndOtherAppsGetTheGlobalProfile() {
        let own = ScrollProfile(smooth: .none, reverse: .both)
        let rule = AppScrollRule(bundleID: "com.example.game", profile: own)
        let settings = ScrollSettings(isEnabled: true, apps: [rule])
        #expect(settings.profile(for: "com.example.game") == own)
        #expect(settings.profile(for: "com.apple.Safari") == ScrollProfile())
        #expect(settings.profile(for: nil) == ScrollProfile())
    }
}
