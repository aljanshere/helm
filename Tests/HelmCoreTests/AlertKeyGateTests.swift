import HelmCore
import Testing

struct AlertKeyGateTests {
    private let gate = AlertKeyGate(shownAt: 100)

    @Test func aFreshPressAfterTheAlertShowsAnswersIt() {
        #expect(gate.admits(pressedAt: 100.2, isRepeat: false))
    }

    @Test func keyRepeatOfTheHeldReturnNeverAnswersIt() {
        #expect(!gate.admits(pressedAt: 100.5, isRepeat: true))
    }

    @Test func aPressThatStartedBeforeTheAlertShowedNeverAnswersIt() {
        #expect(!gate.admits(pressedAt: 99.9, isRepeat: false))
    }
}
