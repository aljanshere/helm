import AppKit
import NotesCore
import Testing
@testable import NotesUI

@MainActor
struct SettingsKeymapTests {
    let store: NoteStore

    init() throws {
        let repository = NotesRepository(db: try NotesCore.Database.inMemory())
        _ = try repository.insert(text: "a")
        store = NoteStore(repository: repository)
        try store.loadWindowData(noteId: nil)
    }

    private func event(_ key: Key, _ modifiers: NSEvent.ModifierFlags = .command) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil,
            characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: key.rawValue
        )!
    }

    @Test func zoomActionsStepAndToast() {
        #expect(Keymap.zoom(for: "zoom-in", from: 1)! == (1.05, "Zoomed to 105%"))
        #expect(Keymap.zoom(for: "zoom-in", from: 1.05)! == (1.1, "Zoomed to 110%"))
        #expect(Keymap.zoom(for: "zoom-out", from: 0.8)! == (0.75, "Zoomed to 75%"))
        #expect(Keymap.zoom(for: "actual-size", from: 1.5)! == (1, "Zoom reset to default"))
        #expect(Keymap.zoom(for: "open-settings", from: 1) == nil)
    }

    @Test func zoomAndSettingsShortcutsReachTheWindow() {
        var actions: [String] = []
        var context = KeymapContext(store: store, window: nil)
        context.onAction = { actions.append($0) }
        #expect(Keymap.handle(event(.equal), context))
        #expect(Keymap.handle(event(.plus), context))
        #expect(Keymap.handle(event(.minus), context))
        #expect(Keymap.handle(event(.comma), context))
        // Actual Size is disabled at 100%.
        #expect(!Keymap.handle(event(.digit0), context))
        #expect(actions == ["zoom-in", "zoom-in", "zoom-out", "open-settings"])
    }

    @Test func escapeFollowsTheSettingUnlessTheFindBarOrSuggestionsTakeIt() {
        #expect(Keymap.escapeBehavior(findHasFocus: false, hasSuggestions: false, setting: .losesFocus) == .losesFocus)
        #expect(
            Keymap.escapeBehavior(findHasFocus: false, hasSuggestions: false, setting: .closesWindow) == .closesWindow
        )
        #expect(Keymap.escapeBehavior(findHasFocus: true, hasSuggestions: false, setting: .closesWindow) == nil)
        #expect(Keymap.escapeBehavior(findHasFocus: false, hasSuggestions: true, setting: .losesFocus) == nil)

        var calls: [String] = []
        var context = KeymapContext(store: store, window: nil)
        context.onEscape = { calls.append("hide") }
        context.onResignFocus = { calls.append("resign") }
        #expect(Keymap.handle(event(.escape, []), context))
        context.escapeBehavior = { .losesFocus }
        #expect(Keymap.handle(event(.escape, []), context))
        #expect(calls == ["hide", "resign"])
    }
}
