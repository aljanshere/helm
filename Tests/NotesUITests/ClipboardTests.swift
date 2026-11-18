import AppKit
import NotesCore
import Testing
@testable import NotesUI

/// Copy As / Export / markdown paste (commands.ts `copy`/`exportAs`, kit.ts `handlePaste`).
@MainActor
struct ClipboardTests {
    @Test(arguments: [
        ("# Title", true), ("- item", true), ("* item", true), ("1. one", true), ("> quote", true),
        ("```js\ncode\n```", true), ("some **bold** text", true), ("see [x](https://y.z)", true),
        ("plain text", false), ("-item", false), ("#", true), ("a # b", false), ("1.5 apples", false),
        ("[x] (y)", false), ("[x](y z)", false), ("text\n- item", false)
    ])
    func pasteDetection(_ text: String, _ expected: Bool) {
        #expect(Clipboard.looksLikeMarkdown(text) == expected)
    }

    @Test func htmlBlockTagsDetected() {
        #expect(Clipboard.hasHTMLBlocks("<meta charset=utf-8><DIV>x</DIV>"))
        #expect(!Clipboard.hasHTMLBlocks("<span>x</span><b>y</b>"))
    }

    @Test func copyAsUsesSelectionElseWholeNote() {
        let view = editor("intro\n\n# Head\n\nsome **bold**\n\n- a\n- b\n\noutro")
        let start = (view.string as NSString).range(of: "Head").location
        let end = NSMaxRange((view.string as NSString).range(of: "- b".dropFirst(2).description, options: .backwards))
        view.setSelectedRange(NSRange(location: start, length: end - start))
        let blocks = Clipboard.selectedBlocks(view)
        #expect(Clipboard.ExportFormat.markdown.render(blocks) == "# Head\n\nsome **bold**\n\n- a\n- b")
        #expect(Clipboard.ExportFormat.plaintext.render(blocks) == "Head\n\nsome bold\n\na\nb")
        #expect(Clipboard.ExportFormat.html.render(blocks)
            == "<h1>Head</h1>\n<p>some <strong>bold</strong></p>\n<ul><li>a</li><li>b</li></ul>")
        view.setSelectedRange(NSRange(location: 0, length: 0))
        #expect(Clipboard.ExportFormat.plaintext.render(Clipboard.selectedBlocks(view)).hasPrefix("intro\n\nHead"))
    }

    @Test func htmlNestsListsAndEscapes() {
        let blocks = MarkdownParser.parse(
            "- [x] a & <b\n  - b\n- c\n\n```js\nx < 1\n```\n\n[l](https://a.b?x=1&y=\"2\")"
        )
        #expect(Clipboard.html(blocks) == """
            <ul><li><input type="checkbox" disabled checked> a &amp; &lt;b<ul><li>b</li></ul></li><li>c</li></ul>
            <pre><code class="language-js">x &lt; 1</code></pre>
            <p><a href="https://a.b?x=1&amp;y=&quot;2&quot;">l</a></p>
            """)
    }

    @Test func deeplink() {
        #expect(Clipboard.deeplink("01ABC") == "notes-app://notes/01ABC")
    }

    @Test(arguments: [
        ("", Clipboard.ExportFormat.markdown, "Untitled.md"), ("\n  \n", .plaintext, "Untitled.txt"),
        ("a/b: c\n\nbody", .html, "ab c.html")
    ])
    func exportFilename(_ markdown: String, _ format: Clipboard.ExportFormat, _ expected: String) {
        #expect(Clipboard.exportFilename(markdown, format) == expected)
    }

    @Test func pasteMarkdownInsertsBlocksAsOneUndoStep() throws {
        let view = editor("start")
        let undo = UndoManager()
        let window = UndoWindow(undo)
        window.contentView = view
        view.setSelectedRange(NSRange(location: 0, length: 5))
        #expect(view.pasteMarkdown(from: pasteboard("# Head\n\n- **a**")))
        #expect(Bridge.toMarkdown(view.textStorage!) == "# Head\n\n- **a**")
        #expect(view.selectedRange() == NSRange(location: view.string.utf16.count, length: 0))
        undo.undo()
        #expect(view.string == "start")
    }

    @Test func pasteStaysPlainForRichContentAndInCode() {
        let view = editor("```\ncode\n```")
        #expect(!view.pasteMarkdown(from: pasteboard("# Head")))
        let other = editor("x")
        #expect(!other.pasteMarkdown(from: pasteboard("# Head", html: "<h1>Head</h1>")))
        #expect(other.pasteMarkdown(from: pasteboard("# Head", html: "<span>Head</span>")))
    }

    @Test func copyWritesPlainTextAndHTML() {
        let view = editor("# Head\n\n**b**")
        view.selectAll(nil)
        let board = NSPasteboard(name: .init("ClipboardTests-\(UUID())"))
        #expect(view.writeSelection(to: board, types: [.string]))
        #expect(board.string(forType: .string) == "Head\n\nb")
        #expect(board.string(forType: .html) == "<h1>Head</h1>\n<p><strong>b</strong></p>")
    }

    private func editor(_ markdown: String) -> NotesTextView {
        let view = NotesTextView()
        view.textStorage!.setAttributedString(Bridge.fromMarkdown(markdown, zoom: 1))
        return view
    }

    private func pasteboard(_ text: String, html: String? = nil) -> NSPasteboard {
        let board = NSPasteboard(name: .init("ClipboardTests-\(UUID())"))
        board.clearContents()
        board.setString(text, forType: .string)
        if let html { board.setString(html, forType: .html) }
        return board
    }
}

/// NSTextView takes its undo manager from the window.
private final class UndoWindow: NSWindow {
    let undo: UndoManager

    init(_ undo: UndoManager) {
        self.undo = undo
        super.init(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
    }

    override var undoManager: UndoManager? { undo }
}
