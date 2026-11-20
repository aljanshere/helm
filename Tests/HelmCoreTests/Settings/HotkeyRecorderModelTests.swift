import Foundation
import Testing
import HelmCore

struct HotkeyRecorderModelTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)
    private let f19 = KeyCombo("ctrl+opt+cmd+f19")
    private let f18 = KeyCombo("ctrl+opt+cmd+f18")

    private func key(_ text: String) throws -> HotkeyRecorderModel.Event {
        .key(try #require(KeyCombo(text)))
    }

    @Test func savesOneAndAHalfSecondsAfterTheLastKey() throws {
        var model = HotkeyRecorderModel(saved: f19)
        let first = model.receive(try key("ctrl+opt+cmd+f17"), at: now)
        #expect(!first)
        let second = model.receive(try key("ctrl+opt+cmd+f18"), at: now + 1)
        #expect(!second)
        let early = model.receive(.tick, at: now + 2.4)
        #expect(!early)
        #expect(model.saved == f19)
        let onTime = model.receive(.tick, at: now + 2.5)
        #expect(onTime)
        #expect(model.saved == f18)
        #expect(model.saveAt == nil)
    }

    /// With Spotlight's shortcut turned off in System Settings, ⌘Space is free; whether macOS holds it is checked
    /// when the keys save, not by the recorder.
    @Test func commandSpaceRecords() throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(try key("cmd+space"), at: now)
        let saved = model.receive(.tick, at: now + 1.5)
        #expect(saved)
        #expect(model.saved == KeyCombo("cmd+space"))
    }

    @Test func showsTheKeysLiveBeforeTheySave() throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(.modifiers([.ctrl, .opt]), at: now)
        #expect(model.shown.modifiers == [.ctrl, .opt])
        #expect(model.shown.keyCode == nil)
        _ = model.receive(try key("ctrl+opt+cmd+f18"), at: now)
        #expect(model.shown.keyCode == f18?.keyCode)
    }

    @Test func returnSavesAtOnce() throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(try key("ctrl+opt+cmd+f18"), at: now)
        let saved = model.receive(try key("return"), at: now + 0.1)
        #expect(saved)
        #expect(model.saved == f18)
    }

    @Test func returnWithNothingRecordedSavesNothing() throws {
        var model = HotkeyRecorderModel(saved: f19)
        let saved = model.receive(try key("return"), at: now)
        #expect(!saved)
        #expect(model.saved == f19)
    }

    @Test func backspaceClearsTheHotkey() throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(try key("ctrl+opt+cmd+f18"), at: now)
        let cleared = model.receive(try key("delete"), at: now + 0.1)
        #expect(cleared)
        #expect(model.saved == nil)
        let late = model.receive(.tick, at: now + 5)
        #expect(!late)
        #expect(model.saved == nil)
    }

    @Test func escapeDropsThePendingKeys() throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(try key("ctrl+opt+cmd+f18"), at: now)
        let escaped = model.receive(try key("esc"), at: now + 0.1)
        let late = model.receive(.tick, at: now + 5)
        #expect(!escaped)
        #expect(!late)
        #expect(model.saved == f19)
        #expect(model.shown.keyCode == f19?.keyCode)
    }

    @Test func aBareLetterIsIgnored() throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(try key("a"), at: now)
        let late = model.receive(.tick, at: now + 5)
        #expect(!late)
        #expect(model.saved == f19)
    }

    @Test(arguments: [
        "shift+a", "cmd+q", "cmd+w", "cmd+h", "cmd+m", "cmd+tab", "cmd+c", "cmd+v", "cmd+x", "cmd+a",
        "cmd+z", "cmd+k", "cmd+,", "shift+cmd+k", "ctrl+p"
    ])
    func aRefusedComboIsNeverSaved(_ text: String) throws {
        var model = HotkeyRecorderModel(saved: f19)
        let refused = model.receive(try key(text), at: now)
        #expect(model.refused == KeyCombo(text), "the recorder can say why it stopped")
        let late = model.receive(.tick, at: now + 5)
        #expect(!refused)
        #expect(!late)
        #expect(model.saved == f19)
        #expect(model.refused == nil)
    }

    /// ⌘W right after the keys used to drop them, so Settings closed with the old hotkey still in place.
    @Test(arguments: ["cmd+w", "cmd+q", "shift+a"])
    func aRefusedComboSavesThePendingKeys(_ text: String) throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(try key("ctrl+opt+cmd+f18"), at: now)
        let saved = model.receive(try key(text), at: now + 0.1)
        #expect(saved)
        #expect(model.saved == f18)
        #expect(model.candidate == nil)
        #expect(model.refused == nil, "the pending keys saved, so nothing was refused")
    }

    @Test func endingBeforeTheDelaySavesThePendingKeys() throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(try key("ctrl+opt+cmd+f18"), at: now)
        let saved = model.receive(.end, at: now + 0.2)
        #expect(saved)
        #expect(model.saved == f18)
        let late = model.receive(.tick, at: now + 5)
        #expect(!late)
    }

    @Test func endingWithNothingPendingSavesNothing() {
        var model = HotkeyRecorderModel(saved: f19)
        let ended = model.receive(.end, at: now)
        #expect(!ended)
        #expect(model.saved == f19)
    }

    @Test func theDefaultHotkeySavesThoughThePanelTableListsIt() throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(try key("opt+space"), at: now)
        let late = model.receive(.tick, at: now + 5)
        #expect(late)
        #expect(model.saved == KeyCombo("opt+space"))
    }

    @Test func aSaveWhileModifiersAreHeldShowsTheSavedCombo() throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(.modifiers([.ctrl, .opt, .cmd]), at: now)
        _ = model.receive(try key("ctrl+opt+cmd+f18"), at: now)
        let saved = model.receive(.tick, at: now + 1.5)
        #expect(saved)
        #expect(model.shown.modifiers == f18?.modifiers)
        #expect(model.shown.keyCode == f18?.keyCode)
    }

    @Test func aBareFunctionKeySaves() throws {
        var model = HotkeyRecorderModel(saved: f19)
        _ = model.receive(try key("f5"), at: now)
        let late = model.receive(.tick, at: now + 5)
        #expect(late)
        #expect(model.saved == KeyCombo("f5"))
    }

    @Test func aKeyThatCannotBeStoredIsIgnored() {
        var model = HotkeyRecorderModel(saved: f19)
        let home = KeyCombo(keyCode: 115, modifiers: [.ctrl, .opt])
        #expect(KeyCombo(home.description) == nil)
        _ = model.receive(.key(home), at: now)
        let late = model.receive(.tick, at: now + 5)
        #expect(!late)
        #expect(model.saved == f19)
    }

    @Test func aModifierOnlyPressSavesNothing() {
        var model = HotkeyRecorderModel(saved: f19)
        let held = model.receive(.modifiers([.ctrl, .opt, .cmd]), at: now)
        #expect(!held)
        let released = model.receive(.modifiers([]), at: now + 0.2)
        #expect(!released)
        let late = model.receive(.tick, at: now + 5)
        #expect(!late)
        #expect(model.saved == f19)
        #expect(model.shown.keyCode == f19?.keyCode)
    }
}
