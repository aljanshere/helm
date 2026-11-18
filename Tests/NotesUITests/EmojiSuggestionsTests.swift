import AppKit
import NotesCore
import Testing
@testable import NotesUI

@MainActor
struct EmojiSuggestionsTests {
    @Test(arguments: [
        (":sm", "sm", NSRange(location: 0, length: 3)),
        ("hi :Smi", "smi", NSRange(location: 3, length: 4)),
        ("hi\t:+1", "+1", NSRange(location: 3, length: 3))
    ])
    func queryAfterLineStartOrSpace(_ prefix: String, _ query: String, _ range: NSRange) {
        let caret = (prefix as NSString).length
        #expect(EmojiSuggestions.match(prefix, caret: caret) == .init(query: query, range: range))
    }

    @Test(arguments: ["hi:sm", ":s", "hi :sm!", ":sm "])
    func noQuery(_ prefix: String) {
        #expect(EmojiSuggestions.match(prefix, caret: (prefix as NSString).length) == nil)
    }

    @Test func prefixMatchesFirstAtMostSeven() {
        #expect(EmojiSuggestions.suggestions("smi").map(\.name) == ["smile", "smiley", "sweat_smile"])
        #expect(EmojiSuggestions.suggestions("a").count == 7)
    }

    @Test func enterInsertsSelectedEmojiOverColonAndQuery() {
        let (view, model) = suggesting("hi :smi")
        #expect(model.items.map(\.emoji) == ["😄", "😃", "😅"])
        #expect(model.handle(event(.arrowRight)))
        #expect(model.handle(event(.arrowDown)))
        #expect(model.selectedIndex == 1)
        #expect(model.handle(event(.enter)))
        #expect(view.string == "hi 😃")
    }

    @Test func escapeDismissesUntilTheMatchMoves() {
        let (view, model) = suggesting("a :smi")
        #expect(model.handle(event(.escape)))
        #expect(model.items.isEmpty)
        view.insertText("l", replacementRange: NSRange(location: NSNotFound, length: 0))
        model.update(view)
        #expect(model.items.isEmpty)
        view.insertText(" :sm", replacementRange: NSRange(location: NSNotFound, length: 0))
        model.update(view)
        #expect(!model.items.isEmpty)
        #expect(!model.handle(event(.a)))
    }

    @Test func noSuggestionsInCodeBlock() {
        let (_, model) = suggesting("```\n:smi\n```", caret: 4)
        #expect(model.items.isEmpty)
    }

    private func suggesting(_ markdown: String, caret: Int? = nil) -> (NotesTextView, EmojiSuggestions) {
        let view = NotesTextView()
        view.textStorage!.setAttributedString(Bridge.fromMarkdown(markdown, zoom: 1))
        view.setSelectedRange(NSRange(location: caret ?? view.textStorage!.length, length: 0))
        let model = EmojiSuggestions()
        model.update(view)
        return (view, model)
    }

    private func event(_ key: Key) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: key.rawValue
        )!
    }
}
