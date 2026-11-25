import AppKit
import NotesCore
import Testing
@testable import NotesUI

@MainActor
struct HeadingFoldEditorTests {
    private func editor(_ markdown: String) -> NotesTextView {
        let view = NotesTextView()
        view.frame = NSRect(x: 0, y: 0, width: 400, height: 400)
        view.textStorage!.setAttributedString(Bridge.fromMarkdown(markdown, zoom: 1))
        view.updateFolds()
        return view
    }

    private func laidOutParagraphStarts(_ view: NotesTextView) -> [Int] {
        let manager = view.textLayoutManager!
        let content = manager.textContentManager!
        manager.ensureLayout(for: content.documentRange)
        var starts: [Int] = []
        manager.enumerateTextLayoutFragments(from: content.documentRange.location) { fragment in
            starts.append(content.offset(from: content.documentRange.location, to: fragment.rangeInElement.location))
            return true
        }
        return starts
    }

    @Test func foldingAHeadingSkipsItsSectionAndReportsTheKey() {
        // Storage "A\none\nB\ntwo\nC": paragraphs start at 0, 2, 6, 8, 12.
        let view = editor("# A\n\none\n\n## B\n\ntwo\n\n# C")
        var reported: Set<String>?
        view.onFoldChange = { reported = $0 }
        view.toggleFold(at: 0)
        #expect(reported == ["0:A"])
        #expect(view.folds.hidden == [2, 6, 8])
        #expect(laidOutParagraphStarts(view) == [0, 12])
        view.toggleFold(at: 0)
        #expect(reported == [])
        #expect(laidOutParagraphStarts(view) == [0, 2, 6, 8, 12])
    }

    @Test func aClickOnTheChevronLeftOfAHeadingFoldsIt() throws {
        let view = editor("# A\n\none\n\n# C\n\ntwo")
        view.textLayoutManager!.ensureLayout(for: view.textLayoutManager!.textContentManager!.documentRange)
        let rect = try #require(view.chevronRect(for: 0))
        #expect(rect.minX == Theme.editorInset.width + 5 - 22)
        #expect(view.heading(atY: NSPoint(x: 200, y: rect.midY)) == 0)
        #expect(view.chevronHit(NSPoint(x: rect.midX, y: rect.midY)) == 0)
        #expect(view.chevronHit(NSPoint(x: rect.maxX + 40, y: rect.midY)) == nil)
    }

    @Test func aFoldedHeadingKeepsAChevronTurnedRight() throws {
        let view = editor("# A\n\none\n\n# C\n\ntwo")
        view.toggleFold(at: 0)
        view.textLayoutManager!.textViewportLayoutController.layoutViewport()
        view.positionChevrons()
        let chevron = try #require(view.folds.views["0:A"])
        #expect(chevron.superview === view)
        #expect(chevron.frame == view.chevronRect(for: 0))
        #expect(chevron.alphaValue == 1)
        #expect(chevron.angle == -90)
        #expect(view.folds.views["0:C"]?.alphaValue == 0)
    }

    @Test func onlyHeadingsInTheViewportGetAChevron() {
        let view = editor((0..<40).map { "# H\($0)\n\nbody" }.joined(separator: "\n\n"))
        let scrollView = NotesEditor.scrollView(for: view)
        scrollView.frame = NSRect(x: 0, y: 0, width: 400, height: 400)
        view.textLayoutManager!.textViewportLayoutController.layoutViewport()
        view.positionChevrons()
        #expect(view.folds.views["0:H0"] != nil)
        #expect(view.folds.views["0:H39"] == nil)
        #expect(scrollView.documentView === view)
    }

    @Test func aFoldFollowsItsHeadingThroughEdits() {
        // Storage "A\none\nC\ntwo": C starts at 6, "two" at 8.
        let view = editor("# A\n\none\n\n# C\n\ntwo")
        view.setSelectedRange(NSRange(location: 1, length: 0))
        view.toggleFold(at: 6)
        view.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(view.folds.hidden == [9])
    }

    @Test func readingOnlyTheEditedParagraphsMatchesAFullRead() {
        let view = editor("# A\n\none\n\n## B\n\ntwo\n\n# A\n\nthree")
        var seed: UInt64 = 7
        func random(_ bound: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(max(bound, 1)))
        }
        let pieces = ["x", "\n", "ab\ncd", "\n\n", ""]
        for step in 0..<300 {
            let length = (view.string as NSString).length
            let location = random(length + 1)
            view.setSelectedRange(NSRange(location: location, length: 0))
            if step % 7 == 0 {
                view.toggleHeading(random(3) + 1)
            } else {
                let range = NSRange(location: location, length: random(min(4, length - location) + 1))
                view.insertText(pieces[random(pieces.count)], replacementRange: range)
            }
            let fresh = NotesTextView()
            fresh.textStorage!.setAttributedString(view.textStorage!)
            fresh.updateFolds()
            #expect(view.folds.starts == fresh.folds.starts, "step \(step)")
            #expect(view.folds.levels == fresh.folds.levels, "step \(step)")
            #expect(view.folds.keys == fresh.folds.keys, "step \(step)")
            if view.folds.starts != fresh.folds.starts { return }
        }
    }

    @Test func foldingWithTheCaretInsideMovesItToTheEndOfTheHeading() {
        let view = editor("# A\n\none\n\n## B\n\ntwo\n\n# C")
        view.setSelectedRange(NSRange(location: 9, length: 0))
        view.toggleFold(at: 0)
        #expect(view.folds.hidden == [2, 6, 8])
        #expect(view.selectedRange() == NSRange(location: 1, length: 0))
        view.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(view.string == "Ax\none\nB\ntwo\nC")
    }

    @Test func returnAtTheEndOfAFoldedHeadingOpensIt() {
        let view = editor("# A\n\none\n\n# C")
        var reported: Set<String>?
        view.onFoldChange = { reported = $0 }
        view.setSelectedRange(NSRange(location: 1, length: 0))
        view.toggleFold(at: 0)
        view.insertNewline(nil)
        view.insertText("x", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(view.string == "A\nx\none\nC")
        #expect(view.folds.hidden.isEmpty)
        #expect(reported == [])
    }

    @Test func anEditInsideAFoldOpensIt() {
        let view = editor("# A\n\none\n\n# C\n\ntwo")
        view.setSelectedRange(NSRange(location: 1, length: 0))
        view.toggleFold(at: 0)
        view.insertText("x", replacementRange: NSRange(location: 4, length: 0))
        #expect(view.string == "A\nonxe\nC\ntwo")
        #expect(view.folds.hidden.isEmpty)
    }

    @Test func findOpensTheFoldsOverItsMatch() {
        let view = editor("# A\n\none\n\n## B\n\ntwo\n\n# C")
        view.setSelectedRange(NSRange(location: 13, length: 0))
        view.toggleFold(at: 6)
        view.toggleFold(at: 0)
        let find = FindController()
        find.textView = view
        find.update("two")
        #expect(view.folds.hidden.isEmpty)
        #expect(view.folds.folded.isEmpty)
        find.next()
        #expect(view.selectedRange() == NSRange(location: 8, length: 3))
    }

    @Test func selectingTextInsideAFoldOpensIt() {
        let view = editor("# A\n\none\n\n# C")
        view.setSelectedRange(NSRange(location: 1, length: 0))
        view.toggleFold(at: 0)
        view.setSelectedRange(NSRange(location: 2, length: 3))
        #expect(view.folds.hidden.isEmpty)
    }
}
