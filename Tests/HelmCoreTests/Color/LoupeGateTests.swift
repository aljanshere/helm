import HelmCore
import Testing

struct LoupeGateTests {
    private let gate = LoupeGate(shownAt: 100)

    @Test func aPressWhileTheLoupeIsOnScreenIsHeld() {
        #expect(gate.holdsHotkeys(pressedAt: 160, loupeOnScreen: true))
    }

    @Test func aPressBeforeTheLoupeWindowShowsIsHeld() {
        #expect(gate.holdsHotkeys(pressedAt: 100.3, loupeOnScreen: false))
    }

    @Test func aPressAfterTheLoupeIsGoneIsLetThrough() {
        #expect(!gate.holdsHotkeys(pressedAt: 100 + LoupeGate.showTimeout, loupeOnScreen: false))
    }
}
