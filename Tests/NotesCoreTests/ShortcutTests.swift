import Testing
@testable import NotesCore

/// Port of the Tauri clone's shortcut.test.tsx; matching is by macOS virtual key code.
struct ShortcutTests {
    @Test func glyphsFollowModifierOrder() {
        #expect(Shortcut(.p, .command, .shift).glyphs == ["⇧", "⌘", "P"])
        #expect(Shortcut(.arrowUp, .command, .control).glyphs == ["⌃", "⌘", "↑"])
        #expect(Shortcut.toggleFormatBar.displayString == "⌥⌘,")
        #expect(Shortcut.zoomDefault.displayString == "⌘0")
        #expect(Shortcut.goBack.displayString == "⌘[")
        #expect(Shortcut(.escape).displayString == "Esc")
        #expect(Shortcut(.enter, .shift).displayString == "⇧↵")
    }

    @Test func matchesExactModifiersAndPhysicalKey() {
        let pin = Shortcut.togglePin
        #expect(pin.matches(keyCode: 0x23, modifiers: [.command, .shift]))
        #expect(!pin.matches(keyCode: 0x23, modifiers: [.command]))
        #expect(Shortcut.goBack.matches(keyCode: 0x21, modifiers: [.command]))
        // ⌥ changes the character (⌥⌘1 types "¡"), not the key code.
        #expect(Shortcut.heading1.matches(keyCode: 0x12, modifiers: [.option, .command]))
    }
}
