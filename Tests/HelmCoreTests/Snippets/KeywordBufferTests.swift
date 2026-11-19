import Carbon.HIToolbox
import Testing
import HelmCore

struct KeywordBufferTests {
    private func type(_ text: String, into buffer: inout KeywordBuffer) -> [KeywordMatch] {
        text.compactMap { buffer.handle(.typed(String($0))) }
    }

    @Test func reportsAKeywordWhenTheBufferEndsWithIt() {
        var buffer = KeywordBuffer(keywords: [";sig"])
        #expect(type("Hello ;si", into: &buffer).isEmpty)
        let match = buffer.handle(.typed("g"))
        #expect(match == KeywordMatch(keyword: ";sig"))
        #expect(match?.deleteCount == 4)
    }

    @Test func matchesKeystrokesThatCarrySeveralCharacters() {
        var buffer = KeywordBuffer(keywords: [";sig"])
        #expect(buffer.handle(.typed(";s")) == nil)
        #expect(buffer.handle(.typed("ig")) == KeywordMatch(keyword: ";sig"))
    }

    @Test func countsDeletesInCharactersNotScalars() {
        var buffer = KeywordBuffer(keywords: [";café"])
        #expect(buffer.handle(.typed(";cafe\u{301}"))?.deleteCount == 5)
    }

    /// ⌫ removes one grapheme, so a ZWJ emoji (3 scalars, 5 UTF-16 units) and a flag (2 scalars) are one each.
    @Test func countsDeletesInGraphemesForZWJEmojiAndFlags() {
        var buffer = KeywordBuffer(keywords: [";👩‍💻🇦🇿"])
        #expect(buffer.handle(.typed(";👩‍💻"))?.deleteCount == nil)
        #expect(buffer.handle(.typed("🇦🇿"))?.deleteCount == 3)
    }

    @Test func clearsAfterAMatchSoTheKeywordCannotFireAgain() {
        var buffer = KeywordBuffer(keywords: [";a", "a;a"])
        #expect(type(";a", into: &buffer) == [KeywordMatch(keyword: ";a")])
        #expect(buffer.text.isEmpty)
        #expect(type(";a", into: &buffer) == [KeywordMatch(keyword: ";a")])
    }

    @Test(arguments: [KeywordEvent.click, .arrow, .commandShortcut, .appSwitch, .caretJump])
    func clearTriggerStopsAPartialKeyword(_ trigger: KeywordEvent) {
        var buffer = KeywordBuffer(keywords: [";sig"])
        _ = type(";si", into: &buffer)
        #expect(buffer.handle(trigger) == nil)
        #expect(buffer.text.isEmpty)
        #expect(buffer.handle(.typed("g")) == nil)
    }

    @Test func backspaceRemovesTheLastCharacterOnly() {
        var buffer = KeywordBuffer(keywords: [";sig"])
        _ = type(";sx", into: &buffer)
        #expect(buffer.handle(.backspace) == nil)
        #expect(type("ig", into: &buffer) == [KeywordMatch(keyword: ";sig")])
    }

    @Test func wordDeleteNeverLeavesAStaleKeywordPrefix() {
        var buffer = KeywordBuffer(keywords: [";sig"])
        _ = type(";sx", into: &buffer)
        #expect(buffer.handle(.caretJump) == nil)
        #expect(type("ig", into: &buffer).isEmpty)
    }

    @Test func prefersTheLongestOverlappingKeyword() {
        var buffer = KeywordBuffer(keywords: ["sig", ";sig"])
        #expect(type(";sig", into: &buffer) == [KeywordMatch(keyword: ";sig")])
        #expect(type("sig", into: &buffer) == [KeywordMatch(keyword: "sig")])
    }

    @Test func matchesCaseSensitively() {
        var buffer = KeywordBuffer(keywords: [";sig"])
        #expect(type(";SIG", into: &buffer).isEmpty)
    }

    @Test func ignoresAnEmptyKeyword() {
        var buffer = KeywordBuffer(keywords: [""])
        #expect(type("abc", into: &buffer).isEmpty)
    }

    struct KeyDown: Sendable {
        let keyCode: Int
        var modifiers: Modifiers = []
        var characters = ""
        let expected: KeywordEvent?
    }

    @Test(arguments: [
        KeyDown(keyCode: kVK_ANSI_S, characters: "s", expected: .typed("s")),
        KeyDown(keyCode: kVK_ANSI_Semicolon, modifiers: .shift, characters: ":", expected: .typed(":")),
        KeyDown(keyCode: kVK_ANSI_V, modifiers: .cmd, characters: "v", expected: .commandShortcut),
        KeyDown(keyCode: kVK_ANSI_A, modifiers: .ctrl, characters: "\u{1}", expected: .caretJump),
        KeyDown(keyCode: kVK_Delete, characters: "\u{7f}", expected: .backspace),
        KeyDown(keyCode: kVK_Delete, modifiers: .opt, characters: "\u{7f}", expected: .caretJump),
        KeyDown(keyCode: kVK_Home, expected: .caretJump),
        KeyDown(keyCode: kVK_PageDown, expected: .caretJump),
        KeyDown(keyCode: kVK_LeftArrow, expected: .arrow),
        KeyDown(keyCode: kVK_UpArrow, modifiers: .shift, expected: .arrow),
        KeyDown(keyCode: kVK_ForwardDelete, characters: "\u{f728}", expected: nil),
        KeyDown(keyCode: kVK_F5, expected: nil)
    ])
    func readsAKeyDown(_ key: KeyDown) {
        let event = KeywordEvent(keyCode: key.keyCode, modifiers: key.modifiers, characters: key.characters)
        #expect(event == key.expected)
    }

    @Test func keepsOnlyTheLast64Characters() {
        let keyword = String(repeating: "k", count: KeywordBuffer.capacity)
        var buffer = KeywordBuffer(keywords: [keyword + "x"])
        #expect(type("x" + String(repeating: "y", count: 100), into: &buffer).isEmpty)
        #expect(buffer.text.count == 64)
        #expect(buffer.text.allSatisfy { $0 == "y" })
        #expect(type(keyword + "x", into: &buffer).isEmpty)
    }
}
