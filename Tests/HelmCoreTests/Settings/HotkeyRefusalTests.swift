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

    /// When a macOS shortcut holds keys the recorder never takes, the message names macOS, not only "cannot".
    @Test func keysTheRecorderRefusesNameTheirOwner() throws {
        let switcher = try #require(KeyCombo("cmd+tab"))
        #expect(HotkeyRefusal(recorderRefused: switcher, systemShortcuts: [switcher]).message
            == "⌘Tab is used by macOS")
        #expect(HotkeyRefusal(recorderRefused: switcher, systemShortcuts: []).message == "⌘Tab cannot be a hotkey")
        let quit = try #require(KeyCombo("cmd+q"))
        #expect(HotkeyRefusal(recorderRefused: quit, systemShortcuts: system).message == "⌘Q cannot be a hotkey")
    }

    @Test func carbonModifiersReadAsKeyCombo() {
        let combo = KeyCombo(keyCode: UInt16(kVK_Space), carbonModifiers: UInt32(cmdKey | optionKey))
        #expect(combo == KeyCombo("opt+cmd+space"))
    }

    /// Entries as `CopySymbolicHotKeys` lists them in the VM: `3 135168` is fn+⌃F, `0 131072` fn+A,
    /// `8 135168` fn+⌃C, `15 135168` fn+⌃R, and `126 135168` ⌃↑, whose arrow always carries fn.
    private var globeShortcuts: Set<KeyCombo> {
        Set([(3, 135_168), (0, 131_072), (8, 135_168), (15, 135_168), (126, 135_168)].compactMap {
            KeyCombo(keyCode: $0.0, carbonModifiers: $0.1)
        })
    }

    @Test func globeShortcutsLeaveTheSameKeysWithoutFnFree() throws {
        for keys in ["ctrl+f", "ctrl+c", "ctrl+r", "a"] {
            #expect(HotkeyRefusal(try #require(KeyCombo(keys)), helmOwner: nil, systemShortcuts: globeShortcuts) == nil)
        }
    }

    @Test func fnOnArrowsAndFunctionKeysStillBlocks() throws {
        let ctrlUp = HotkeyRefusal(try #require(missionControl), helmOwner: nil, systemShortcuts: globeShortcuts)
        #expect(ctrlUp?.message == "⌃Up is used by macOS")
        #expect(KeyCombo(keyCode: UInt16(kVK_F11), carbonModifiers: 0x20000) == KeyCombo("f11"))
    }

    @Test func aBareLetterSaysItCannotBeAHotkey() throws {
        let refusal = HotkeyRefusal(recorderRefused: try #require(KeyCombo("a")), systemShortcuts: globeShortcuts)
        #expect(refusal.message == "A cannot be a hotkey")
    }
}
