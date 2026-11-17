import Testing
import HelmCore

struct KeyComboTests {
    @Test func parsesOptionSpace() throws {
        let combo = try #require(KeyCombo("opt+space"))
        #expect(combo.keyCode == 0x31)
        #expect(combo.modifiers == [.opt])
        #expect(combo.description == "opt+space")
    }

    @Test func parsesTheVerifyHotkey() throws {
        let combo = try #require(KeyCombo("ctrl+opt+cmd+f19"))
        #expect(combo.keyCode == 0x50)
        #expect(combo.modifiers == [.ctrl, .opt, .cmd])
        #expect(combo.description == "ctrl+opt+cmd+f19")
    }

    @Test func printsModifiersInCanonicalOrder() throws {
        #expect(try #require(KeyCombo("cmd+shift+ctrl+k")).description == "ctrl+shift+cmd+k")
    }

    @Test(arguments: ["opt+", "", "+", "opt+nope", "hyper+a", "opt+opt+a", "Opt+space", "opt+space+"])
    func rejects(_ text: String) {
        #expect(KeyCombo(text) == nil)
    }

    @Test func mapsModifiersToCarbonBits() throws {
        #expect(try #require(KeyCombo("cmd+a")).carbonModifiers == 0x0100)
        #expect(try #require(KeyCombo("shift+a")).carbonModifiers == 0x0200)
        #expect(try #require(KeyCombo("opt+a")).carbonModifiers == 0x0800)
        #expect(try #require(KeyCombo("ctrl+a")).carbonModifiers == 0x1000)
        #expect(try #require(KeyCombo("ctrl+opt+cmd+f19")).carbonModifiers == 0x1900)
        #expect(try #require(KeyCombo("f19")).carbonModifiers == 0)
    }
}
