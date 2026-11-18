import ApplicationServices
import HelmCore
import Testing

struct MenuShortcutTests {
    private static func text(char: String?, modifiers: AXMenuItemModifiers = [], glyph: Int? = nil) -> String? {
        MenuShortcut.combo(char: char, modifiers: modifiers, glyph: glyph)?.description
    }

    @Test(arguments: [("B", "cmd+b"), ("b", "cmd+b"), ("T", "cmd+t"), ("1", "cmd+1"), (",", "cmd+,")])
    func commandKeys(char: String, combo: String) {
        #expect(Self.text(char: char) == combo)
    }

    @Test func shiftCommand() {
        #expect(Self.text(char: "K", modifiers: .shift) == "shift+cmd+k")
    }

    @Test func optionCommand() {
        #expect(Self.text(char: "M", modifiers: .option) == "opt+cmd+m")
    }

    @Test func everyModifierInMenuOrder() {
        #expect(Self.text(char: "F", modifiers: [.shift, .option, .control]) == "ctrl+opt+shift+cmd+f")
    }

    @Test func noCommandBitDropsCommand() {
        #expect(Self.text(char: "F", modifiers: [.noCommand, .control]) == "ctrl+f")
    }

    @Test(arguments: [
        (0x17, "cmd+delete"), (0x64, "cmd+left"), (0x65, "cmd+right"), (0x68, "cmd+up"), (0x6A, "cmd+down"),
        (0x0B, "cmd+return"), (0x1B, "cmd+esc"), (0x09, "cmd+space"), (0x02, "cmd+tab"),
        (0x6F, "cmd+f1"), (0x7A, "cmd+f12"), (0x89, "cmd+f15")
    ])
    func glyphKeys(glyph: Int, combo: String) {
        #expect(Self.text(char: "\u{8}", glyph: glyph) == combo)
    }

    @Test func nullGlyphFallsBackToTheCharacter() {
        #expect(Self.text(char: "B", glyph: 0) == "cmd+b")
    }

    @Test func noCharAndNoGlyphIsNoShortcut() {
        #expect(Self.text(char: nil) == nil)
        #expect(Self.text(char: "") == nil)
    }

    @Test(arguments: ["+", "?", "\u{F72C}"])
    func keysWithoutAKeyComboNameAreNoShortcut(_ char: String) {
        #expect(Self.text(char: char) == nil)
    }
}
