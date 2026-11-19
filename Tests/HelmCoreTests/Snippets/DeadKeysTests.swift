import Carbon.HIToolbox
import Testing
import HelmCore

@MainActor
struct DeadKeysTests {
    /// A key-down as the tap sees it: the event's own text is its key's plain letter, empty for a dead key.
    private struct Key {
        let keyCode: Int
        var modifiers: Modifiers = []
        var characters = ""
    }

    private static func layout(_ id: String) -> DeadKeys? {
        let filter = [kTISPropertyInputSourceID: id] as CFDictionary
        guard let sources = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource],
              let source = sources.first else { return nil }
        return DeadKeys(source)
    }

    private static let space = Key(keyCode: kVK_Space, characters: " ")
    private static let backspace = Key(keyCode: kVK_Delete, characters: "\u{8}")
    private static func letter(_ keyCode: Int, _ text: String) -> Key { Key(keyCode: keyCode, characters: text) }
    private static func opt(_ keyCode: Int) -> Key { Key(keyCode: keyCode, modifiers: .opt) }

    /// Feeds the keys through the dead keys of `layout` into a buffer and returns its text.
    private func buffer(_ layout: String, _ keys: [Key], hotkeys: Set<KeyCombo> = []) throws -> String {
        var deadKeys = try #require(Self.layout(layout))
        deadKeys.hotkeys = hotkeys
        var buffer = KeywordBuffer(keywords: [])
        for key in keys {
            let event = deadKeys.event(
                keyCode: key.keyCode, modifiers: key.modifiers, capsLock: false, characters: key.characters
            )
            if let event { _ = buffer.handle(event) }
        }
        return buffer.text
    }

    private static let caf = [
        Key(keyCode: kVK_ANSI_Semicolon, characters: ";"), letter(kVK_ANSI_C, "c"), letter(kVK_ANSI_A, "a"),
        letter(kVK_ANSI_F, "f")
    ]

    @Test(arguments: [
        (kVK_ANSI_E, kVK_ANSI_E, "e", "é"), (kVK_ANSI_U, kVK_ANSI_U, "u", "ü"), (kVK_ANSI_N, kVK_ANSI_N, "n", "ñ"),
        (kVK_ANSI_E, kVK_ANSI_X, "x", "´x"), (kVK_ANSI_E, kVK_Space, " ", "´")
    ])
    func composesTheKeyAfterADeadKey(dead: Int, next: Int, plain: String, shown: String) throws {
        let keys = Self.caf + [Self.opt(dead), Self.letter(next, plain)]
        #expect(try buffer("com.apple.keylayout.US", keys) == ";caf" + shown)
    }

    @Test func keysAfterAComposedLetterReadAsTyped() throws {
        let keys = [
            Key(keyCode: kVK_ANSI_Semicolon, characters: ";"), Self.opt(kVK_ANSI_U), Self.letter(kVK_ANSI_U, "u"),
            Self.letter(kVK_ANSI_B, "b"), Self.letter(kVK_ANSI_E, "e"), Self.letter(kVK_ANSI_R, "r")
        ]
        #expect(try buffer("com.apple.keylayout.US", keys) == ";über")
    }

    @Test func backspaceRemovesThePendingAccentAndNotALetter() throws {
        let keys = Self.caf + [Self.opt(kVK_ANSI_E), Self.backspace, Self.letter(kVK_ANSI_E, "e")]
        #expect(try buffer("com.apple.keylayout.US", keys) == ";cafe")
    }

    @Test func plainLettersStayPlain() throws {
        let keys = Self.caf + [Self.letter(kVK_ANSI_E, "e"), Self.space]
        #expect(try buffer("com.apple.keylayout.US", keys) == ";cafe ")
    }

    @Test func anEventPostedWithItsOwnTextKeepsThatText() throws {
        #expect(try buffer("com.apple.keylayout.US", [Self.letter(0, "ş"), Self.letter(0, "ə")]) == "şə")
    }

    @Test func aMovingKeyEndsThePendingAccent() throws {
        let keys = [Self.opt(kVK_ANSI_E), Key(keyCode: kVK_LeftArrow), Self.letter(kVK_ANSI_E, "e")]
        #expect(try buffer("com.apple.keylayout.US", keys) == "e")
    }

    @Test func aHotkeysKeyNeitherTypesNorStartsAnAccent() throws {
        let keys = Self.caf + [Self.opt(kVK_ANSI_E), Self.letter(kVK_ANSI_E, "e")]
        let hotkeys: Set = [KeyCombo(keyCode: UInt16(kVK_ANSI_E), modifiers: .opt)]
        #expect(try buffer("com.apple.keylayout.US", keys, hotkeys: hotkeys) == ";cafe")
    }

    @Test func aHotkeysKeyLeavesAPendingAccentPending() throws {
        let keys = Self.caf + [Self.opt(kVK_ANSI_E), Self.opt(kVK_ANSI_U), Self.letter(kVK_ANSI_E, "e")]
        let hotkeys: Set = [KeyCombo(keyCode: UInt16(kVK_ANSI_U), modifiers: .opt)]
        #expect(try buffer("com.apple.keylayout.US", keys, hotkeys: hotkeys) == ";café")
    }

    @Test func aDeadKeyAfterADeadKeyTypesTheFirstAccentAndWaits() throws {
        let keys = [Self.opt(kVK_ANSI_E), Self.opt(kVK_ANSI_E), Self.letter(kVK_ANSI_E, "e")]
        #expect(try buffer("com.apple.keylayout.US", keys) == "´é")
    }

    @Test(arguments: ["com.apple.keylayout.USExtended", "com.apple.keylayout.USInternational-PC"])
    func composesOnOtherLayoutsWithDeadKeys(layout: String) throws {
        let keys = layout.hasSuffix("PC")
            ? [Key(keyCode: kVK_ANSI_Quote, characters: "'"), Self.letter(kVK_ANSI_E, "e")]
            : [Self.opt(kVK_ANSI_E), Self.letter(kVK_ANSI_E, "e")]
        #expect(try buffer(layout, keys) == "é")
    }
}
