import Foundation
import Testing
import HelmCore

struct PanelStateTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private let shown = PanelState.shown(actionRanAt: nil)

    @Test func hotkeyTogglesThePanel() {
        let (shown, showEffects) = PanelState.initial.reduce(.hotkey(now))
        #expect(shown == .shown(actionRanAt: nil))
        #expect(showEffects == [.show])

        let (hidden, hideEffects) = shown.reduce(.hotkey(now))
        #expect(hidden == .hidden(popToRootAt: now + 90))
        #expect(hideEffects == [.hide, .handFocusBack, .scheduleTimer(now + 90)])
    }

    @Test func resignToOwnChildWindowKeepsThePanel() {
        let (state, effects) = shown.reduce(.resignedKey(toOwnChildWindow: true, at: now))
        #expect(state == shown)
        #expect(effects.isEmpty)
    }

    @Test func resignToAnotherWindowHidesAndLeavesTheKeyboardThere() {
        let (state, effects) = shown.reduce(.resignedKey(toOwnChildWindow: false, at: now))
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
        let (state, effects) = shown.reduce(.escape(EscapeContext(searchHasText: true), at: now))
        #expect(state == shown)
        #expect(effects == [.clearSearch])
    }

    @Test func escapeWithEmptyFieldHides() {
        let (state, effects) = shown.reduce(.escape(EscapeContext(searchHasText: false), at: now))
        #expect(state == .hidden(popToRootAt: now + 90))
        #expect(effects == [.hide, .handFocusBack, .scheduleTimer(now + 90)])
    }

    @Test func escapeOnAPushedScreenPopsOneScreenAndStays() {
        let empty = EscapeContext(searchHasText: false, navigation: .pushed)
        #expect(shown.reduce(.escape(empty, at: now)) == (shown, [.popScreen]))
        let typed = EscapeContext(searchHasText: true, navigation: .pushed)
        #expect(shown.reduce(.escape(typed, at: now)) == (shown, [.clearSearch]))
    }

    @Test func escapeOnAHotkeyOpenedScreenHidesAndPopsToRootNow() {
        let context = EscapeContext(searchHasText: false, navigation: .openedByHotkey)
        #expect(shown.reduce(.escape(context, at: now)) == (.hidden(popToRootAt: nil), [
            .hide, .handFocusBack, .popToRoot
        ]))
        let typed = EscapeContext(searchHasText: true, navigation: .openedByHotkey)
        #expect(shown.reduce(.escape(typed, at: now)) == (shown, [.clearSearch]))
    }

    @Test func commandEscapePopsToRootAndBackspaceInAnEmptyFieldPopsAScreen() {
        #expect(shown.reduce(.popToRootRequested) == (shown, [.popToRoot]))
        #expect(shown.reduce(.backspaceInEmptyField(.pushed)) == (shown, [.popScreen]))
        #expect(shown.reduce(.backspaceInEmptyField(.openedByHotkey)) == (shown, [.popScreen]))
        #expect(shown.reduce(.backspaceInEmptyField(.root)) == (shown, []))
    }

    @Test func closeDefaultWaitsAndCloseImmediatePopsNow() {
        #expect(shown.reduce(.close(.default, at: now)) == (.hidden(popToRootAt: now + 90), [
            .hide, .handFocusBack, .scheduleTimer(now + 90)
        ]))
        #expect(shown.reduce(.close(.immediate, at: now)) == (.hidden(popToRootAt: nil), [
            .hide, .handFocusBack, .popToRoot
        ]))
    }

    @Test func timerPopsToRootNinetySecondsAfterHide() {
        let (hidden, effects) = shown.reduce(.hotkey(now))
        #expect(effects.contains(.scheduleTimer(now + 90)))
        let (state, popEffects) = hidden.reduce(.timerFired)
        #expect(state == .hidden(popToRootAt: nil))
        #expect(popEffects == [.popToRoot])
    }

    @Test func rootDelayIsAtLeastFiveSeconds() {
        let (state, effects) = shown.reduce(.hotkey(now), popToRootTimeout: 0)
        #expect(state == .hidden(popToRootAt: now + 5))
        #expect(effects == [.hide, .handFocusBack, .scheduleTimer(now + 5)])
    }

    @Test func showCancelsThePendingTimer() {
        let (state, effects) = PanelState.hidden(popToRootAt: now + 90).reduce(.hotkey(now + 5))
        #expect(state == shown)
        #expect(effects == [.cancelTimer, .show])
        #expect(state.reduce(.timerFired).1.isEmpty)
    }

    @Test func anActionThatClosesTheWindowCapsTheDelayAtFifteenSeconds() {
        let (state, effects) = shown.reduce(.commandRan(closesWindow: true, at: now))
        #expect(state == .hidden(popToRootAt: now + 15))
        #expect(effects == [.hide, .handFocusBack, .scheduleTimer(now + 15)])
    }

    @Test func aCommandThatShowsAHelmWindowLeavesItTheKeyboard() {
        let (state, effects) = shown.reduce(.helmWindowOpened(at: now))
        #expect(state == .hidden(popToRootAt: now + 15))
        #expect(effects == [.hide, .scheduleTimer(now + 15)])
    }

    @Test func aChosenWindowsAppGetsTheKeyboard() {
        let (state, effects) = shown.reduce(.windowChosen(pid: 42, at: now))
        #expect(state == .hidden(popToRootAt: now + 15))
        #expect(effects == [.hide, .focusApp(42), .scheduleTimer(now + 15)])
    }

    @Test func aHideWithinTwoSecondsOfAnActionIsCapped() {
        let (afterAction, effects) = shown.reduce(.commandRan(closesWindow: false, at: now))
        #expect(afterAction == .shown(actionRanAt: now))
        #expect(effects.isEmpty)
        #expect(afterAction.reduce(.escape(EscapeContext(searchHasText: false), at: now + 1.9)).0
            == .hidden(popToRootAt: now + 16.9))
        #expect(afterAction.reduce(.close(.default, at: now + 2)).0 == .hidden(popToRootAt: now + 92))
    }

    @Test func theCapKeepsAShorterTimeoutAndTheRootFloor() {
        #expect(shown.reduce(.commandRan(closesWindow: true, at: now), popToRootTimeout: 5).0
            == .hidden(popToRootAt: now + 5))
        #expect(shown.reduce(.commandRan(closesWindow: true, at: now), popToRootTimeout: 0).0
            == .hidden(popToRootAt: now + 5))
    }

    @Test func reopeningForgetsTheAction() {
        let afterAction = PanelState.shown(actionRanAt: now)
        let (hidden, _) = afterAction.reduce(.commandRan(closesWindow: true, at: now))
        let (reopened, _) = hidden.reduce(.hotkey(now + 1))
        #expect(reopened == shown)
        #expect(reopened.reduce(.hotkey(now + 1.5)).0 == .hidden(popToRootAt: now + 91.5))
    }

    @Test func resignToTheActionPanelKeepsTheActionTime() {
        let afterAction = PanelState.shown(actionRanAt: now)
        #expect(afterAction.reduce(.resignedKey(toOwnChildWindow: true, at: now + 0.5)) == (afterAction, []))
    }
}
