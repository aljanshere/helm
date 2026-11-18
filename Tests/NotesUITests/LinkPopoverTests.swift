import AppKit
import Testing
@testable import NotesUI

@MainActor
struct LinkPopoverTests {
    @Test(arguments: [
        ("see https://example.com now", 10, NSRange(location: 4, length: 19)),
        ("see https://example.com now", 4, NSRange(location: 4, length: 19)),
        ("see https://example.com now", 23, NSRange(location: 4, length: 19)),
        ("a\nword", 2, NSRange(location: 2, length: 4)),
        ("a\nword", 1, NSRange(location: 0, length: 1))
    ])
    func caretExpandsToItsWord(_ text: String, _ caret: Int, _ expected: NSRange) {
        #expect(editor(text).wordRange(at: caret) == expected)
    }

    @Test(arguments: [("a  b", 2), ("", 0)])
    func noWordBetweenSpaces(_ text: String, _ caret: Int) {
        #expect(editor(text).wordRange(at: caret) == nil)
    }

    @Test func linkIsSetAndRemovedOnTheStorage() {
        let view = editor("see example now")
        view.setLink("https://example.com", in: NSRange(location: 4, length: 7))
        #expect(Bridge.toMarkdown(view.textStorage!) == "see [example](https://example.com) now")
        let link = view.link(covering: NSRange(location: 5, length: 2))
        #expect(link?.range == NSRange(location: 4, length: 7))
        #expect(link?.href == "https://example.com")
        #expect(view.link(covering: NSRange(location: 2, length: 4)) == nil)
        view.setLink(nil, in: NSRange(location: 4, length: 7))
        #expect(Bridge.toMarkdown(view.textStorage!) == "see example now")
    }

    @Test func linkRunSpansDifferentlyFormattedText() {
        let view = editor("[**a** b](https://x.y)")
        #expect(view.link(covering: NSRange(location: 2, length: 1))?.range == NSRange(location: 0, length: 3))
    }

    private func editor(_ markdown: String) -> NotesTextView {
        let view = NotesTextView()
        view.textStorage!.setAttributedString(Bridge.fromMarkdown(markdown, zoom: 1))
        return view
    }
}
