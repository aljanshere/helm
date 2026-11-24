import AppKit
import NotesCore
import SwiftUI
import Testing
@testable import NotesUI

@MainActor
struct CaretCenterTests {
    /// The caret's middle is the middle of the letters beside it, from their top to their baseline: on the first
    /// line, a later paragraph, a list item, a wrapped line, the empty last line once typed in, and the placeholder.
    @Test(arguments: [
        ("dbl", ""), ("x\n\ndbl", ""), ("- dbl", ""), ("x\n\n" + String(repeating: "dbl ", count: 40) + "dbl", ""),
        ("x", "dbl"), ("", "")
    ], [0.75, 1, 1.5, 2])
    func caretCentersOnTheLetters(_ note: (markdown: String, typedOnNewLine: String), _ zoom: Double) throws {
        let view = editor(note.markdown, zoom: zoom)
        view.setSelectedRange(NSRange(location: view.textStorage!.length, length: 0))
        if !note.typedOnNewLine.isEmpty { view.insertNewline(nil) }
        let caret = try #require(caretRect(view))
        if !note.typedOnNewLine.isEmpty {
            view.insertText(note.typedOnNewLine, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        let end = try #require(caretRect(view))
        let letters = note.markdown.isEmpty
            ? try #require(inkRows(view, near: caret, columns: caret.maxX + 1..<caret.maxX + 60 * zoom))
            : try #require(inkRows(view, near: end, columns: end.minX - 20 * zoom..<end.minX - 0.5))
        #expect(abs(caret.midY - (letters.top + letters.baseline) / 2) <= 1, "caret \(caret) letters \(letters)")
    }

    /// Body lines keep the look's spacing: an empty note and a one-line note are one 20.3-point line tall, and each
    /// wrapped line adds 20.3 points, all times the zoom.
    @Test(arguments: [0.75, 1, 1.5])
    func bodyLinesKeepTheirHeight(_ zoom: Double) {
        let line = Theme.bodyLineHeight * zoom
        let insets = 2 * Theme.editorInset.height
        #expect(abs(editor("", zoom: zoom).textHeight - insets - line) < 0.01)
        #expect(abs(editor("dbl", zoom: zoom).textHeight - insets - line) < 0.01)
        let wrapped = editor(String(repeating: "dbl ", count: 60), zoom: zoom)
        let lines = (wrapped.textHeight - insets) / line
        #expect(lines > 2 && abs(lines - lines.rounded()) < 0.01)
    }

    /// Typing line after line in a note taller than the window keeps the whole last line, and the padding under it,
    /// above the bottom bar.
    @Test(arguments: [0.75, 1, 1.25, 1.5])
    func typingAtTheEndShowsTheLastLine(_ zoom: Double) throws {
        let (view, window) = noteTypedToTheCap(zoom: zoom)
        let clip = try #require(window.contentView as? NSScrollView).contentView
        #expect(abs(clip.bounds.maxY - clip.contentInsets.bottom - view.frame.height) < 0.5, "\(clip.bounds)")
    }

    /// With the note's end in view, a Return higher up leaves the text where it is: the new line pushes the end down.
    @Test(arguments: [0.75, 1, 1.5])
    func returnMidNoteKeepsTheScroll(_ zoom: Double) throws {
        let (view, window) = noteTypedToTheCap(zoom: zoom)
        let clip = try #require(window.contentView as? NSScrollView).contentView
        let scrolled = clip.bounds.minY
        view.setSelectedRange(NSRange(location: 35 * "dbl.\n".count + 4, length: 0))
        view.insertNewline(nil)
        window.displayIfNeeded()
        #expect(clip.bounds.minY == scrolled)
    }

    /// Deleting most of a note taller than the window shrinks the view to the visible area at once, so there is no
    /// empty space below the text to scroll into.
    @Test func deletingTheEndShrinksTheView() throws {
        let (view, window) = noteTypedToTheCap(zoom: 1)
        let start = 5 * "dbl.\n".count
        view.setSelectedRange(NSRange(location: start, length: (view.string as NSString).length - start))
        view.delete(nil)
        window.displayIfNeeded()
        let clip = try #require(window.contentView as? NSScrollView).contentView
        let visible = clip.bounds.height - clip.contentInsets.top - clip.contentInsets.bottom
        #expect(abs(view.frame.height - visible) < 0.5, "\(view.frame) visible \(visible)")
    }

    /// A notes editor at the window's 860-point cap after typing 41 lines, and its window.
    private func noteTypedToTheCap(zoom: Double) -> (NotesTextView, NSWindow) {
        let view = NotesTextView()
        let scrollView = NotesEditor.scrollView(for: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: Theme.windowWidth, height: 860), styleMask: .borderless,
            backing: .buffered, defer: false
        )
        window.contentView = scrollView
        var environment = EnvironmentValues()
        environment.notesZoom = zoom
        NotesEditor.apply(environment, to: scrollView)
        let typed = NSRange(location: NSNotFound, length: 0)
        for _ in 0..<40 {
            view.insertText("dbl.", replacementRange: typed)
            view.insertNewline(nil)
            window.displayIfNeeded()
        }
        view.insertText("dbl.", replacementRange: typed)
        window.displayIfNeeded()
        return (view, window)
    }

    private func editor(_ markdown: String, zoom: Double) -> NotesTextView {
        let view = NotesTextView()
        view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
        view.zoom = zoom
        view.textStorage!.setAttributedString(Bridge.fromMarkdown(markdown, zoom: zoom))
        view.typingAttributes = view.typingAttributes(for: .paragraph)
        view.textLayoutManager!.ensureLayout(for: view.textLayoutManager!.documentRange)
        return view
    }

    /// The caret's rect as the selection draws it, in view points.
    private func caretRect(_ view: NotesTextView) -> CGRect? {
        let manager = view.textLayoutManager!
        let content = manager.textContentManager!
        manager.ensureLayout(for: manager.documentRange)
        guard let location = content.location(content.documentRange.location, offsetBy: view.selectedRange().location)
        else { return nil }
        var caret: CGRect?
        let origin = view.textContainerOrigin
        manager.enumerateTextSegments(
            in: NSTextRange(location: location), type: .selection, options: []
        ) { _, rect, _, _ in
            caret = rect.offsetBy(dx: origin.x, dy: origin.y)
            return false
        }
        return caret
    }

    /// The drawn line of letters in `columns` nearest `caret`'s middle: from its top row to its baseline, the row
    /// that most columns end on, in view points.
    private func inkRows(
        _ view: NotesTextView, near caret: CGRect, columns span: Range<CGFloat>
    ) -> (top: CGFloat, baseline: CGFloat)? {
        view.textLayoutManager!.textViewportLayoutController.layoutViewport()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        let scale = CGFloat(rep.pixelsWide) / view.bounds.width
        let columns = Int((span.lowerBound * scale).rounded(.up))..<Int((span.upperBound * scale).rounded(.down))
        let rows = max(0, Int((caret.minY - 4) * scale))..<min(rep.pixelsHigh, Int((caret.maxY + 4) * scale))
        func alpha(_ column: Int, _ row: Int) -> CGFloat { rep.colorAt(x: column, y: row)?.alphaComponent ?? 0 }
        let peak = columns.flatMap { column in rows.map { alpha(column, $0) } }.max() ?? 0
        func isInk(_ column: Int, _ row: Int) -> Bool { peak > 0 && alpha(column, row) > peak * 0.35 }
        var lines: [Range<Int>] = []
        for row in rows where columns.contains(where: { isInk($0, row) }) {
            if let last = lines.last, last.upperBound == row {
                lines[lines.count - 1] = last.lowerBound..<row + 1
            } else {
                lines.append(row..<row + 1)
            }
        }
        let middle = caret.midY * scale
        let distance = { (line: Range<Int>) in abs(CGFloat(line.lowerBound + line.upperBound) / 2 - middle) }
        guard let line = lines.min(by: { distance($0) < distance($1) }) else { return nil }
        var ends: [Int: Int] = [:]
        for column in columns {
            if let end = line.last(where: { isInk(column, $0) }) { ends[end, default: 0] += 1 }
        }
        guard let baseline = ends.max(by: { ($0.value, $0.key) < ($1.value, $1.key) })?.key else { return nil }
        return (CGFloat(line.lowerBound) / scale, CGFloat(baseline + 1) / scale)
    }
}
