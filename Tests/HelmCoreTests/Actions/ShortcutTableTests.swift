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
        ("cmd+esc", .popToRoot)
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
}
