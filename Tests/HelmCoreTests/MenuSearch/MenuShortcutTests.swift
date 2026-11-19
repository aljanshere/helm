import ApplicationServices
import HelmCore
import Testing

struct MenuShortcutTests {
    private static func text(char: String?, modifiers: AXMenuItemModifiers = [], glyph: Int? = nil) -> String? {
        MenuShortcut(char: char, modifiers: modifiers, glyph: glyph)?.combo?.description
    }

    private static func caps(char: String?, modifiers: AXMenuItemModifiers = [], glyph: Int? = nil) -> String? {
        MenuShortcut(char: char, modifiers: modifiers, glyph: glyph)?.keycaps.joined(separator: " ")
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

    /// Window › Center reports modifiers 28: Control, no Command, and the Fn bit.
    @Test func fnBitLeadsTheKeycapsAndHasNoCombo() {
        let center = AXMenuItemModifiers(rawValue: 28)
        #expect(Self.caps(char: "C", modifiers: center) == "fn ⌃ C")
        #expect(Self.text(char: "C", modifiers: center) == nil)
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

    struct Item: Sendable {
        let char: String
        var modifiers: AXMenuItemModifiers = []
        var glyph: Int?
        let caps: String
    }

    @Test(arguments: [
        Item(char: "B", caps: "⌘ B"), Item(char: ",", caps: "⌘ ,"),
        Item(char: "K", modifiers: .shift, caps: "⇧ ⌘ K"), Item(char: "M", modifiers: .option, caps: "⌥ ⌘ M"),
        Item(char: "F", modifiers: [.shift, .option, .control], caps: "⌃ ⌥ ⇧ ⌘ F"),
        Item(char: "F", modifiers: [.noCommand, .control], caps: "⌃ F"),
        Item(char: "\u{8}", glyph: 0x17, caps: "⌘ ⌫"), Item(char: "\u{8}", glyph: 0x64, caps: "⌘ ←"),
        Item(char: "\u{8}", glyph: 0x0B, caps: "⌘ ↩"), Item(char: "\u{8}", glyph: 0x09, caps: "⌘ Space"),
        Item(char: "\u{8}", glyph: 0x6F, caps: "⌘ F1"), Item(char: "B", glyph: 0, caps: "⌘ B")
    ])
    func keycapsForKeysWithAKeyComboName(_ item: Item) {
        #expect(Self.caps(char: item.char, modifiers: item.modifiers, glyph: item.glyph) == item.caps)
    }

    @Test(arguments: [
        Item(char: "?", caps: "⌘ ?"), Item(char: "?", modifiers: .shift, caps: "⇧ ⌘ ?"), Item(char: "+", caps: "⌘ +"),
        Item(char: "\u{7F}", glyph: 0x0A, caps: "⌘ ⌦"), Item(char: "\u{F728}", caps: "⌘ ⌦"),
        Item(char: "\u{F72C}", glyph: 0x62, caps: "⌘ ⇞"), Item(char: "\u{F72C}", caps: "⌘ ⇞"),
        Item(char: "\u{F72D}", glyph: 0x6B, caps: "⌘ ⇟"), Item(char: "\u{F729}", glyph: 0x66, caps: "⌘ ↖"),
        Item(char: "\u{F729}", caps: "⌘ ↖"), Item(char: "\u{F72B}", glyph: 0x69, caps: "⌘ ↘"),
        Item(char: "\u{3}", glyph: 0x04, caps: "⌘ ⌤"), Item(char: "\u{3}", caps: "⌘ ⌤")
    ])
    func keysWithoutAKeyComboNameStillShowKeycaps(_ item: Item) {
        #expect(Self.caps(char: item.char, modifiers: item.modifiers, glyph: item.glyph) == item.caps)
        #expect(Self.text(char: item.char, modifiers: item.modifiers, glyph: item.glyph) == nil)
    }

    @Test func functionKeyCharactersWithoutAGlyph() {
        #expect(Self.text(char: "\u{F702}") == "cmd+left")
        #expect(Self.caps(char: "\u{F702}") == "⌘ ←")
        #expect(Self.caps(char: "\u{F716}") == "⌘ F19")
    }

    @Test func unknownControlCharactersAreNoShortcut() {
        #expect(Self.caps(char: "\u{1}") == nil)
        #expect(Self.caps(char: "\u{F7FF}") == nil)
    }
}
