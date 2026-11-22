import Testing
import HelmCore

struct ShortcutTableTests {
    @Test func noTwoShortcutsShareKeys() {
        let keys = ShortcutTable.bindings.map(\.keys)
        let repeated = Dictionary(grouping: keys) { $0 }.filter { $0.value.count > 1 }.keys.map(\.description)
        #expect(repeated.isEmpty)
    }

    @Test func everyShortcutHasKeys() {
        #expect(Set(ShortcutTable.bindings.map(\.shortcut)) == Set(Shortcut.allCases))
    }

    @Test(arguments: [
        ("return", Shortcut.primaryAction), ("cmd+return", .secondaryAction), ("ctrl+p", .previousRow),
        ("ctrl+n", .nextRow), ("cmd+k", .toggleActionPanel), ("shift+cmd+k", .toggleAboutMenu),
        ("shift+cmd+c", .copy), ("cmd+w", .closeWindow), ("cmd+q", .closeWindow), ("ctrl+shift+x", .deleteAll),
        ("cmd+esc", .popToRoot), ("cmd+o", .openRecent), ("opt+cmd+i", .showPackageContents),
        ("opt+cmd+c", .copySecondary), ("ctrl+cmd+c", .copyName), ("shift+cmd+h", .hide), ("ctrl+shift+q", .quit),
        ("ctrl+opt+shift+q", .forceQuit), ("cmd+r", .refresh)
    ])
    func readsTheSpecTable(_ text: String, _ shortcut: Shortcut) throws {
        #expect(ShortcutTable.shortcut(for: try #require(KeyCombo(text))) == shortcut)
    }

    @Test func showsTheFirstBindingAsKeycaps() {
        #expect(ShortcutTable.keys(for: .previousRow).description == "up")
        #expect(ShortcutTable.keys(for: .copy).description == "shift+cmd+c")
    }

    @Test func plainCommandKeysAreNotShortcuts() throws {
        #expect(ShortcutTable.shortcut(for: try #require(KeyCombo("cmd+c"))) == nil)
    }

    @Test func commandDigitsOpenTheFirstNineResults() throws {
        #expect(ShortcutTable.number(for: try #require(KeyCombo("cmd+1"))) == 1)
        #expect(ShortcutTable.number(for: try #require(KeyCombo("cmd+9"))) == 9)
        #expect(ShortcutTable.number(for: try #require(KeyCombo("cmd+0"))) == nil)
        #expect(ShortcutTable.number(for: try #require(KeyCombo("shift+cmd+1"))) == nil)
        #expect(ShortcutTable.bindings.allSatisfy { ShortcutTable.number(for: $0.keys) == nil })
    }
}
