import AppKit
import NotesCore
import Testing
@testable import NotesUI

@MainActor
struct BlockLayoutFragmentTests {
    @Test(arguments: [
        ("1. a\n2. b\n3. c", 2, 3),
        ("1. a\n\npara\n\n1. b", 2, 1),
        ("1. a\n   - x\n2. b", 2, 2),
        ("1. a\n   1. x\n   2. y", 2, 2),
        ("1. a\n   1. x\n2. b\n   1. y", 3, 1),
        ("1. a\n- b\n1. c", 2, 1)
    ])
    func orderedNumbersCountPreviousSiblings(_ markdown: String, _ paragraph: Int, _ expected: Int) {
        let text = Bridge.fromMarkdown(markdown, zoom: 1)
        #expect(BlockLayoutFragment.orderedNumbers(in: text)[paragraphStarts(text)[paragraph]] == expected)
    }

    /// The serializer drops an empty paragraph, so the lists around it save as one; the editor numbers them as one.
    @Test func orderedNumbersContinueAcrossEmptyParagraph() {
        let item = { (text: String) in Block.list(kind: .ordered, items: [ListItem([.text(text)])]) }
        let blocks = [item("a"), .paragraph([]), item("b"), .paragraph([.text("x")]), item("c")]
        let text = Bridge.attributedString(from: blocks, zoom: 1)
        let numbers = BlockLayoutFragment.orderedNumbers(in: text)
        #expect(paragraphStarts(text).map { numbers[$0] } == [1, nil, 2, nil, 1])
        #expect(Bridge.toMarkdown(text) == "1. a\n2. b\n\nx\n\n1. c")
    }

    /// An ordered item added at the end continues the count its indent has reached there.
    @Test(arguments: [
        ("1. a\n2. b", [2]), ("1. a\n   1. x\n   2. y", [1, 2]), ("1. a\n- b", [0]), ("1. a\n\npara", []), ("", [])
    ])
    func orderedCountsOpenAtTheEnd(_ markdown: String, _ open: [Int]) {
        #expect(BlockLayoutFragment.orderedCounts(in: Bridge.fromMarkdown(markdown, zoom: 1)).open == open)
    }

    @Test func orderedNumbersOfLongListInOnePass() {
        let text = Bridge.fromMarkdown((1...2_000).map { "\($0). item" }.joined(separator: "\n"), zoom: 1)
        var numbers: [Int: Int] = [:]
        let elapsed = ContinuousClock().measure { numbers = BlockLayoutFragment.orderedNumbers(in: text) }
        #expect(numbers.values.max() == 2_000)
        #expect(elapsed < .milliseconds(50))
    }

    @Test func bulletGetsBlockFragmentAndPlainDoesNot() {
        let fragments = layoutFragments(editor("- bullet\n\nplain"))
        #expect(fragments.count == 2)
        #expect((fragments.first as? BlockLayoutFragment)?.block == .bullet(indent: 0))
        #expect(!(fragments.last is BlockLayoutFragment))
    }

    /// Numbers and joins depend on neighbours, so an edit must re-create the fragments after it too.
    @Test func editRecreatesFollowingFragments() {
        let view = editor("1. a\n2. b\n3. c")
        let before = layoutFragments(view).last
        view.setSelectedRange(NSRange(location: 1, length: 0))
        view.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(layoutFragments(view).last !== before)
    }

    /// Only the run of decorated and empty paragraphs around an edit, plus one paragraph each side, is re-created.
    @Test func editRecreatesOnlyItsRun() {
        let view = editor("one\n\ntwo\n\n1. a\n2. b\n\nthree\n\nfour")
        let before = layoutFragments(view)
        view.setSelectedRange(NSRange(location: 8, length: 1))
        view.toggleMark(.bold)
        #expect(zip(before, layoutFragments(view)).map { $0 === $1 } == [true, false, false, false, false, true])
    }

    /// Numbering continues across an empty paragraph, so a block change before it re-creates the list after it.
    @Test func blockChangeRecreatesListAfterEmptyParagraph() {
        let view = editor("1. a\n\nx\n\n1. b\n2. c\n3. d")
        view.setSelectedRange(NSRange(location: 3, length: 0))
        view.deleteBackward(nil)
        let before = layoutFragments(view).last
        view.setSelectedRange(NSRange(location: 0, length: 0))
        view.toggleList(.bullet)
        #expect(layoutFragments(view).last !== before)
        #expect(Bridge.toMarkdown(view.textStorage!) == "- a\n1. b\n2. c\n3. d")
    }

    @Test func clickInTaskGutterTogglesCheckbox() throws {
        let view = editor("- [ ] task")
        let frame = try #require(layoutFragments(view).first).layoutFragmentFrame
        let origin = view.textContainerOrigin
        #expect(!view.toggleTask(at: NSPoint(x: origin.x + frame.minX + 4, y: origin.y + frame.midY)))
        #expect(view.toggleTask(at: NSPoint(x: origin.x + frame.minX - 4, y: origin.y + frame.minY + 4)))
        #expect(Bridge.toMarkdown(view.textStorage!) == "- [x] task")
    }

    /// After a toggle the fragments below are re-created; a click must still hit the task under it, and only it.
    @Test func clickMapsToOneTaskAtZoom2() {
        let view = editor("- [ ] a\n  - [ ] b\n- [ ] c", zoom: 2)
        let gutters = layoutFragments(view).compactMap { $0 as? BlockLayoutFragment }.map { fragment in
            fragment.gutterRect.offsetBy(dx: fragment.layoutFragmentFrame.minX, dy: fragment.layoutFragmentFrame.minY)
        }
        let origin = view.textContainerOrigin
        let expected = ["- [x] a\n  - [ ] b\n- [ ] c", "- [x] a\n  - [x] b\n- [ ] c", "- [x] a\n  - [x] b\n- [x] c"]
        for (gutter, markdown) in zip(gutters, expected) {
            #expect(view.toggleTask(at: NSPoint(x: origin.x + gutter.midX, y: origin.y + gutter.maxY - 1)))
            #expect(Bridge.toMarkdown(view.textStorage!) == markdown)
        }
    }

    /// The empty line after a trailing newline must sit where its first character will. After two Enters the last
    /// paragraph is empty, and TextKit 2 lays that line out from the typing attributes right under it, without the
    /// paragraph's spacing: typing then moves it down by that spacing (known issue, unfixed).
    @Test(arguments: [1, 2])
    func trailingEmptyLineKeepsItsPlaceWhenTypedIn(_ enters: Int) throws {
        let view = editor("```\ncode\n```\n\nafter")
        view.setSelectedRange(NSRange(location: view.textStorage!.length, length: 0))
        let after = lineTop(view, at: 5)
        for _ in 0..<enters { view.insertNewline(nil) }
        let caret = view.selectedRange().location
        let empty = try #require(lineTop(view, at: caret))
        view.insertText("h", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(lineTop(view, at: 5) == after)
        guard enters == 2 else { return #expect(lineTop(view, at: caret) == empty) }
        withKnownIssue { #expect(lineTop(view, at: caret) == empty) }
    }

    /// The empty last item has no character, so no fragment: its marker shows at once, where its first character's
    /// fragment draws it, and only it goes with Backspace. Left of the caret's text one shape shows per line: the
    /// item's marker, and the line above's marker or text.
    @Test(arguments: [
        ("", "- "), ("", "* "), ("", "1. "), ("", "[ ] "), ("- a", "\n"), ("1. a", "\n"), ("- [x] a", "\n"),
        ("- a", "\n\t"), ("a", "\n- ")
    ], [1, 1.25, 1.5, 2])
    func emptyLastItemShowsItsMarker(_ edit: (markdown: String, keys: String), _ zoom: Double) throws {
        let (markdown, keys) = edit
        let shapes = markdown.isEmpty ? 1 : 2
        let view = editor(markdown, zoom: zoom)
        view.setSelectedRange(NSRange(location: view.textStorage!.length, length: 0))
        for key in keys {
            switch key {
            case "\n": view.insertNewline(nil)
            case "\t": view.insertTab(nil)
            default: view.insertText(String(key), replacementRange: NSRange(location: NSNotFound, length: 0))
            }
        }
        let gutter = try #require(caretRect(view)).minX
        let shown = markerRects(view, leftOf: gutter)
        #expect(shown.count == shapes)
        try #require(shown.count == shapes)
        view.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(markerRects(view, leftOf: gutter) == shown)
        view.deleteBackward(nil)
        view.deleteBackward(nil)
        let after = markerRects(view, leftOf: gutter)
        // An emptied note draws its placeholder instead.
        #expect(Array(after.prefix(shapes - 1)) == shown.dropLast())
        #expect(!after.contains(shown[shapes - 1]))
    }

    /// Every list marker, typed-in or on the empty last item, shares the caret's vertical centre at every zoom.
    @Test(arguments: [
        ("x\n- a", ""), ("x\n1. a", ""), ("x\n- [ ] a", ""), ("x\n- [x] a", ""),
        ("x", "- "), ("x", "1. "), ("x", "[ ] "), ("x", "[x] ")
    ], [0.75, 1, 1.5, 2])
    func markerCentresOnCaretLine(_ edit: (markdown: String, typed: String), _ zoom: Double) throws {
        let view = editor(edit.markdown, zoom: zoom)
        let end = view.textStorage!.length
        view.setSelectedRange(NSRange(location: edit.typed.isEmpty ? end - 1 : end, length: 0))
        if !edit.typed.isEmpty { view.insertNewline(nil) }
        for key in edit.typed {
            view.insertText(String(key), replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        let origin = view.textContainerOrigin
        let line = try #require(lineBounds(view, at: view.selectedRange().location))
            .offsetBy(dx: origin.x, dy: origin.y)
        let caret = try #require(caretRect(view))
        let marker = try #require(markerRects(view, leftOf: caret.minX).last)
        #expect(abs(marker.midY - line.midY) <= 0.5, "marker \(marker) line \(line)")
    }

    /// A code block's padding sits on its outer paragraphs, inside their fragments, and follows the block's edges.
    @Test func codeBlockPaddingOnOuterParagraphs() throws {
        let view = editor("x\n```\na\nb\n```\nafter")
        let storage = try #require(view.textStorage)
        let spacing = { (location: Int) in
            let style = storage.attribute(.paragraphStyle, at: location, effectiveRange: nil) as? NSParagraphStyle
            return [style?.paragraphSpacingBefore, style?.paragraphSpacing]
        }
        #expect(spacing(2) == [10, 0])
        #expect(spacing(4) == [0, 18])
        #expect(layoutFragments(view)[1].textLineFragments.first?.typographicBounds.minY == 10)
        let code = try #require(storage.attribute(.noteBlock, at: 2, effectiveRange: nil))
        storage.addAttribute(.noteBlock, value: code, range: NSRange(location: 6, length: 5))
        #expect(spacing(4) == [0, 0])
        #expect(spacing(6) == [0, 18])
    }

    private func editor(_ markdown: String, zoom: Double = 1) -> NotesTextView {
        let view = NotesTextView()
        view.frame = NSRect(x: 0, y: 0, width: 400, height: 300)
        view.zoom = zoom
        view.textStorage!.setAttributedString(Bridge.fromMarkdown(markdown, zoom: zoom))
        return view
    }

    /// Top of the line holding `offset` (the empty line after a trailing newline included), in container coordinates.
    private func lineTop(_ view: NotesTextView, at offset: Int) -> CGFloat? {
        lineBounds(view, at: offset)?.minY
    }

    /// Bounds of the line holding `offset`, as `lineTop` finds it, in container coordinates: the caret's height.
    private func lineBounds(_ view: NotesTextView, at offset: Int) -> CGRect? {
        let content = view.textLayoutManager!.textContentManager!
        var bounds: CGRect?
        view.textLayoutManager!.enumerateTextLayoutFragments(from: nil, options: .ensuresLayout) { fragment in
            let start = content.offset(from: content.documentRange.location, to: fragment.rangeInElement.location)
            let line = fragment.textLineFragments.first { line in
                NSLocationInRange(offset - start, line.characterRange)
                    || line.characterRange.length == 0 && line.characterRange.location == offset - start
            }
            if let line {
                let origin = fragment.layoutFragmentFrame.origin
                bounds = line.typographicBounds.offsetBy(dx: origin.x, dy: origin.y)
            }
            return line == nil
        }
        return bounds
    }

    /// The caret's line segment, in view points.
    private func caretRect(_ view: NotesTextView) -> CGRect? {
        let content = view.textLayoutManager!.textContentManager!
        guard let location = content.location(content.documentRange.location, offsetBy: view.selectedRange().location)
        else { return nil }
        var caret: CGRect?
        view.textLayoutManager!.enumerateTextSegments(
            in: NSTextRange(location: location), type: .standard, options: .rangeNotRequired
        ) { _, segment, _, _ in
            caret = segment.offsetBy(dx: view.textContainerOrigin.x, dy: view.textContainerOrigin.y)
            return false
        }
        return caret
    }

    /// Bounds of each run of rows with drawn pixels left of `maxX`, top to bottom, in view points.
    private func markerRects(_ view: NotesTextView, leftOf maxX: CGFloat) -> [CGRect] {
        view.textLayoutManager!.textViewportLayoutController.layoutViewport()
        let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
        view.cacheDisplay(in: view.bounds, to: rep)
        let scale = CGFloat(rep.pixelsWide) / view.bounds.width
        var rects: [CGRect] = []
        var current: CGRect?
        for row in 0..<rep.pixelsHigh {
            let drawn = (0..<Int(maxX * scale)).filter { (rep.colorAt(x: $0, y: row)?.alphaComponent ?? 0) > 0.1 }
            guard let first = drawn.first, let last = drawn.last else {
                if let rect = current { rects.append(rect) }
                current = nil
                continue
            }
            let line = CGRect(x: first, y: row, width: last - first + 1, height: 1)
            current = current?.union(line) ?? line
        }
        if let rect = current { rects.append(rect) }
        return rects.map {
            CGRect(x: $0.minX / scale, y: $0.minY / scale, width: $0.width / scale, height: $0.height / scale)
        }
    }

    private func paragraphStarts(_ text: NSAttributedString) -> [Int] {
        var starts: [Int] = []
        (text.string as NSString).enumerateSubstrings(
            in: NSRange(location: 0, length: text.length), options: [.byParagraphs, .substringNotRequired]
        ) { _, range, _, _ in starts.append(range.location) }
        return starts
    }

    private func layoutFragments(_ view: NotesTextView) -> [NSTextLayoutFragment] {
        var fragments: [NSTextLayoutFragment] = []
        view.textLayoutManager!.enumerateTextLayoutFragments(from: nil, options: .ensuresLayout) { fragment in
            fragments.append(fragment)
            return true
        }
        return fragments
    }
}
