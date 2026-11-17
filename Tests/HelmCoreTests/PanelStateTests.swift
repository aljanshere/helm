import Foundation
import Testing
import HelmCore

struct PanelStateTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func hotkeyTogglesThePanel() {
        let (shown, showEffects) = PanelState.initial.reduce(.hotkey(now))
        #expect(shown == .shown)
        #expect(showEffects == [.show])

        let (hidden, hideEffects) = shown.reduce(.hotkey(now))
        #expect(hidden == .hidden(popToRootAt: now + 90))
        #expect(hideEffects == [.hide, .scheduleTimer(now + 90)])
    }

    @Test func resignToOwnChildWindowKeepsThePanel() {
        let (state, effects) = PanelState.shown.reduce(.resignedKey(toOwnChildWindow: true, at: now))
        #expect(state == .shown)
        #expect(effects.isEmpty)
    }

    @Test func resignToAnotherWindowHides() {
        let (state, effects) = PanelState.shown.reduce(.resignedKey(toOwnChildWindow: false, at: now))
        #expect(state == .hidden(popToRootAt: now + 90))
        #expect(effects == [.hide, .scheduleTimer(now + 90)])
    }

    @Test func resignAfterHideDoesNothing() {
        let hidden = PanelState.hidden(popToRootAt: now + 90)
        let (state, effects) = hidden.reduce(.resignedKey(toOwnChildWindow: false, at: now + 1))
        #expect(state == hidden)
        #expect(effects.isEmpty)
    }

    @Test func escapeWithTextClearsAndStays() {
        let (state, effects) = PanelState.shown.reduce(.escape(EscapeContext(searchHasText: true), at: now))
        #expect(state == .shown)
        #expect(effects == [.clearSearch])
    }

    @Test func escapeWithEmptyFieldHides() {
        let (state, effects) = PanelState.shown.reduce(.escape(EscapeContext(searchHasText: false), at: now))
        #expect(state == .hidden(popToRootAt: now + 90))
        #expect(effects == [.hide, .scheduleTimer(now + 90)])
    }

    @Test func closeDefaultWaitsAndCloseImmediatePopsNow() {
        #expect(PanelState.shown.reduce(.close(.default, at: now)) == (.hidden(popToRootAt: now + 90), [
            .hide, .scheduleTimer(now + 90)
        ]))
        #expect(PanelState.shown.reduce(.close(.immediate, at: now)) == (.hidden(popToRootAt: nil), [
            .hide, .popToRoot
        ]))
    }

    @Test func timerPopsToRootNinetySecondsAfterHide() {
        let (hidden, effects) = PanelState.shown.reduce(.hotkey(now))
        #expect(effects.contains(.scheduleTimer(now + 90)))
        let (state, popEffects) = hidden.reduce(.timerFired)
        #expect(state == .hidden(popToRootAt: nil))
        #expect(popEffects == [.popToRoot])
    }

    @Test func rootDelayIsAtLeastFiveSeconds() {
        let (state, effects) = PanelState.shown.reduce(.hotkey(now), popToRootTimeout: 0)
        #expect(state == .hidden(popToRootAt: now + 5))
        #expect(effects == [.hide, .scheduleTimer(now + 5)])
    }

    @Test func showCancelsThePendingTimer() {
        let (state, effects) = PanelState.hidden(popToRootAt: now + 90).reduce(.hotkey(now + 5))
        #expect(state == .shown)
        #expect(effects == [.cancelTimer, .show])
        #expect(state.reduce(.timerFired).1.isEmpty)
    }
}
