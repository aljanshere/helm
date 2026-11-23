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

    @Test func theSecondPressOfAQuickDoublePressNeverAnswersAConfirmAlert() {
        let confirm = AlertKeyGate.confirm(shownAt: 100)
        for delay in [0, 0.03, 0.06, 0.15, 0.249] {
            #expect(!confirm.admits(pressedAt: 100 + delay, isRepeat: false))
        }
        #expect(confirm.admits(pressedAt: 100.25, isRepeat: false))
        #expect(confirm.admits(pressedAt: 100.4, isRepeat: false))
    }
}
