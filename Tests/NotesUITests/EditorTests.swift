import AppKit
import Testing
@testable import NotesUI

@MainActor
struct EditorTests {
    // Same canonical fixtures as NotesCoreTests/MarkdownTests.
    @Test(arguments: [
        "# One\n\n## Two\n\n### Three",
        "- a\n- b\n  - nested",
        "1. one\n2. two\n   1. inner",
        "1. a\n   - b\n2. c",
        "- a\n  1. b\n- c",
        "- [ ] todo\n- [x] done\n  - [ ] sub",
        "- a\n  b",
        "```js\nconst a = 1;\n\nreturn a;\n```",
        "[link](https://example.com) and **bold** *it* ~~gone~~ `code` <u>under</u>",
        "**bold [link](https://x.y) tail**",
        "<u>**both**</u> and ***bi*** and [Foo](https://en.wikipedia.org/wiki/Foo_\\(bar\\))",
        "> quote\n> line two\n>\n> second paragraph",
        "before\n\n---\n\nafter",
        "- a\n\npara\n\n1. b",
        "line one\nline two"
    ])
    func bridgeRoundTrips(_ markdown: String) {
        #expect(Bridge.toMarkdown(Bridge.fromMarkdown(markdown, zoom: 1)) == markdown)
    }

    /// A list inside a quote degrades to quote text, escaped by the serializer.
    @Test func listInQuoteDegradesToEscapedText() {
        #expect(Bridge.toMarkdown(Bridge.fromMarkdown("> quote\n>\n> - item", zoom: 1)) == "> quote\n>\n> \\- item")
    }

    @Test func whitespaceLeavesMarksAndEqualRunsMerge() {
        let text = NSMutableAttributedString(string: "x bold y ab c")
        text.addAttribute(.noteBold, value: true, range: NSRange(location: 1, length: 6))
        // Same marks, different presentation: one run.
        let italic = { (size: CGFloat) -> [NSAttributedString.Key: Any] in
            [.noteItalic: true, .font: NSFont.systemFont(ofSize: size)]
        }
        text.addAttributes(italic(9), range: NSRange(location: 9, length: 1))
        text.addAttributes(italic(7), range: NSRange(location: 10, length: 1))
        text.addAttribute(.noteStrike, value: true, range: NSRange(location: 11, length: 1))
        #expect(Bridge.toMarkdown(text) == "x **bold** y *ab* c")
    }

    @Test func editInsideHeadingKeepsBlock() {
        let storage = NotesTextStorage()
        storage.setAttributedString(Bridge.fromMarkdown("# Title", zoom: 1))
        storage.replaceCharacters(in: NSRange(location: 2, length: 0), with: "X")
        #expect(storage.string == "TiXtle")
        #expect(storage.attribute(.noteBlock, at: 2, effectiveRange: nil) as? BlockAttr == .heading(1))
        #expect((storage.attribute(.font, at: 2, effectiveRange: nil) as? NSFont)?.pointSize == Theme.h1Size)
    }

    @Test func enterInBulletContinuesBullet() {
        let view = editor("- one", caret: 3)
        view.insertNewline(nil)
        view.insertText("two", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(Bridge.toMarkdown(view.textStorage!) == "- one\n- two")
    }

    @Test(arguments: [("# Title", 5, "# Title\n\nx"), ("# Title\n\nbody", 5, "# Title\n\nx\n\nbody")])
    func enterAtEndOfHeadingStartsParagraph(_ markdown: String, _ caret: Int, _ expected: String) {
        let view = editor(markdown, caret: caret)
        view.insertNewline(nil)
        view.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(Bridge.toMarkdown(view.textStorage!) == expected)
    }

    @Test func typingKeepsCaretAfterInsertedText() {
        let view = editor("Welcome", caret: 0)
        view.insertText("#", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(view.selectedRange() == NSRange(location: 1, length: 0))
        view.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(view.string == "#xWelcome")
    }

    @Test func joiningParagraphsTakesFirstBlockAndKeepsCaret() {
        let view = editor("# Head\n\nbody", caret: 5)
        view.deleteBackward(nil)
        #expect(view.selectedRange() == NSRange(location: 4, length: 0))
        #expect(Bridge.toMarkdown(view.textStorage!) == "# Headbody")
        #expect((view.textStorage!.attribute(.font, at: 6, effectiveRange: nil) as? NSFont)?.pointSize == Theme.h1Size)
    }

    private func editor(_ markdown: String, caret: Int) -> NotesTextView {
        let view = NotesTextView()
        view.textStorage!.setAttributedString(Bridge.fromMarkdown(markdown, zoom: 1))
        view.setSelectedRange(NSRange(location: caret, length: 0))
        return view
    }

    /// The overlay scroller's track runs between the title area and the bottom bar, inset once, not twice.
    @Test func scrollerTravelsBetweenChromeInsetsOnce() throws {
        let view = NotesTextView()
        let scrollView = NotesEditor.scrollView(for: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [], backing: .buffered, defer: true
        )
        window.contentView = scrollView
        view.textStorage!.setAttributedString(
            Bridge.fromMarkdown((1...200).map { "line \($0)" }.joined(separator: "\n\n"), zoom: 1)
        )
        let scroller = try #require(scrollView.verticalScroller)
        let knob = { (scroll: (Any?) -> Void) in
            scroll(nil)
            scrollView.reflectScrolledClipView(scrollView.contentView)
            return scrollView.convert(scroller.rect(for: .knob), from: scroller)
        }
        let bottom = knob(view.scrollToEndOfDocument)
        let top = knob(view.scrollToBeginningOfDocument)
        #expect(scrollView.isFlipped && scroller.scrollerStyle == .overlay && scrollView.horizontalScroller == nil)
        #expect(scroller.frame.minY == NotesEditor.chromeInsets.top)
        #expect(scroller.frame.maxY == 300 - NotesEditor.chromeInsets.bottom)
        #expect(top.minY >= scroller.frame.minY && bottom.maxY <= scroller.frame.maxY && bottom.minY > top.minY)
    }

}
