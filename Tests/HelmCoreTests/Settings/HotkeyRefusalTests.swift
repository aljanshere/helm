import Carbon.HIToolbox
import Testing
import HelmCore

struct HotkeyRefusalTests {
    private let commandSpace = KeyCombo("cmd+space")
    private let missionControl = KeyCombo("ctrl+up")

    private var system: Set<KeyCombo> {
        Set([commandSpace, KeyCombo("opt+cmd+space"), missionControl].compactMap(\.self))
    }

    @Test func spotlightKeysNameSpotlight() throws {
        let refusal = HotkeyRefusal(try #require(commandSpace), helmOwner: nil, systemShortcuts: system)
        #expect(refusal?.message == "⌘Space is used by Spotlight")
        let finder = HotkeyRefusal(try #require(KeyCombo("opt+cmd+space")), helmOwner: nil, systemShortcuts: system)
        #expect(finder?.message == "⌥⌘Space is used by Spotlight")
    }

    @Test func anotherMacOSShortcutNamesMacOS() throws {
        let refusal = HotkeyRefusal(try #require(missionControl), helmOwner: nil, systemShortcuts: system)
        #expect(refusal?.message == "⌃Up is used by macOS")
    }

    @Test func aHelmOwnerComesFirst() throws {
        let refusal = HotkeyRefusal(try #require(commandSpace), helmOwner: "Calculator", systemShortcuts: system)
        #expect(refusal?.message == "Used by Calculator")
    }

    @Test func freeKeysAreNotRefused() throws {
        #expect(HotkeyRefusal(try #require(KeyCombo("opt+space")), helmOwner: nil, systemShortcuts: system) == nil)
    }

    @Test func spotlightKeysTurnedOffInSystemSettingsAreFree() throws {
        #expect(HotkeyRefusal(try #require(commandSpace), helmOwner: nil, systemShortcuts: []) == nil)
    }

    @Test func unregisterableKeysSaySo() throws {
        #expect(HotkeyRefusal.notAllowed(try #require(KeyCombo("ctrl+opt+cmd+f19"))).message
            == "⌃⌥⌘F19 cannot be a hotkey")
    }

    /// The recorder never takes ⌘Space, and when Spotlight holds it the message names Spotlight, not only "cannot".
    @Test func keysTheRecorderRefusesNameTheirOwner() throws {
        let space = try #require(commandSpace)
        #expect(HotkeyRefusal(recorderRefused: space, systemShortcuts: system).message
            == "⌘Space is used by Spotlight")
        #expect(HotkeyRefusal(recorderRefused: space, systemShortcuts: []).message == "⌘Space cannot be a hotkey")
        let quit = try #require(KeyCombo("cmd+q"))
        #expect(HotkeyRefusal(recorderRefused: quit, systemShortcuts: system).message == "⌘Q cannot be a hotkey")
    }

    @Test func carbonModifiersReadAsKeyCombo() {
        let combo = KeyCombo(keyCode: UInt16(kVK_Space), carbonModifiers: UInt32(cmdKey | optionKey))
        #expect(combo == KeyCombo("opt+cmd+space"))
    }
}
