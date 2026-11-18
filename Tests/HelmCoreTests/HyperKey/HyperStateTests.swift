import Foundation
import Testing
import HelmCore

struct HyperStateTests {
    let start = Date(timeIntervalSinceReferenceDate: 1_000)

    func run(_ events: [HyperEvent], includeShift: Bool = true) -> [HyperOutput] {
        var state = HyperState.initial
        return events.map { event in
            let (next, output) = state.reduce(event, includeShift: includeShift)
            state = next
            return output
        }
    }

    func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    @Test func holdPlusKeyAddsAllFourModifiers() {
        let outputs = run([.hyperDown(at: at(0)), .otherKeyDown, .otherKeyUp, .hyperUp(at: at(0.2))])
        #expect(outputs[1] == HyperOutput(addedModifiers: [.ctrl, .opt, .cmd, .shift]))
        #expect(outputs[2] == HyperOutput(addedModifiers: [.ctrl, .opt, .cmd, .shift]))
        #expect(outputs[3] == HyperOutput())
    }

    @Test func includeShiftOffLeavesShiftOut() {
        let outputs = run([.hyperDown(at: at(0)), .otherKeyDown], includeShift: false)
        #expect(outputs[1].addedModifiers == [.ctrl, .opt, .cmd])
    }

    @Test func quickPressTogglesCapsLock() {
        let outputs = run([.hyperDown(at: at(0)), .hyperUp(at: at(0.1))])
        #expect(outputs == [HyperOutput(), HyperOutput(togglesCapsLock: true)])
    }

    @Test func pressWithKeyInBetweenDoesNotToggle() {
        let outputs = run([.hyperDown(at: at(0)), .otherKeyDown, .otherKeyUp, .hyperUp(at: at(0.1))])
        #expect(!outputs[3].togglesCapsLock)
    }

    @Test func releasingAKeyPressedBeforeHyperStillToggles() {
        let outputs = run([.hyperDown(at: at(0)), .otherKeyUp, .hyperUp(at: at(0.1))])
        #expect(outputs[2].togglesCapsLock)
    }

    @Test func longHoldWithNoKeyDoesNotToggle() {
        let outputs = run([.hyperDown(at: at(0)), .hyperUp(at: at(HyperState.quickPressLimit))])
        #expect(!outputs[1].togglesCapsLock)
    }

    @Test func hyperKeyRepeatKeepsThePressStart() {
        let outputs = run([.hyperDown(at: at(0)), .hyperDown(at: at(0.5)), .hyperDown(at: at(0.9)),
                           .hyperUp(at: at(1.2))])
        #expect(outputs.allSatisfy { !$0.togglesCapsLock && $0.addedModifiers.isEmpty })
    }

    @Test func hyperKeyRepeatKeepsAQuickPressQuick() {
        let outputs = run([.hyperDown(at: at(0)), .hyperDown(at: at(0.4)), .hyperUp(at: at(0.5))])
        #expect(outputs[2].togglesCapsLock)
    }

    @Test func otherKeyRepeatKeepsAddingModifiers() {
        let outputs = run([.hyperDown(at: at(0)), .otherKeyDown, .otherKeyDown, .otherKeyDown], includeShift: false)
        #expect(outputs.dropFirst().allSatisfy { $0.addedModifiers == [.ctrl, .opt, .cmd] })
    }

    @Test func keysAfterReleaseAreUntouched() {
        let outputs = run([.hyperDown(at: at(0)), .otherKeyDown, .hyperUp(at: at(0.1)), .otherKeyDown, .otherKeyUp])
        #expect(outputs[3] == HyperOutput())
        #expect(outputs[4] == HyperOutput())
    }

    @Test func releaseWithoutPressDoesNothing() {
        #expect(run([.otherKeyDown, .hyperUp(at: at(0))]) == [HyperOutput(), HyperOutput()])
    }

    @Test func resetWhileHeldReleasesWithoutModifiersOrToggle() {
        let outputs = run([.hyperDown(at: at(0)), .otherKeyDown, .reset, .otherKeyDown, .otherKeyUp,
                           .hyperUp(at: at(0.1))])
        #expect(Array(outputs[2...]) == Array(repeating: HyperOutput(), count: 4))
    }

    @Test func quickPressAfterResetTogglesAgain() {
        let outputs = run([.hyperDown(at: at(0)), .reset, .hyperDown(at: at(5)), .hyperUp(at: at(5.1))])
        #expect(outputs[3].togglesCapsLock)
    }

    @Test func nextQuickPressTogglesAgain() {
        let outputs = run([.hyperDown(at: at(0)), .otherKeyDown, .hyperUp(at: at(0.1)),
                           .hyperDown(at: at(1)), .hyperUp(at: at(1.1))])
        #expect(!outputs[2].togglesCapsLock)
        #expect(outputs[4].togglesCapsLock)
    }
}
