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

    @Test(arguments: [NSRange(location: 1, length: 6), NSRange(location: 0, length: 6)])
    func aSelectionAcrossAFoldOpensIt(selection: NSRange) {
        // Storage "A\none\nC\ntwo": from the end of A into C (Shift+Down), and from the start of C up to A (Shift+Up).
        let view = editor("# A\n\none\n\n# C\n\ntwo")
        view.setSelectedRange(NSRange(location: 1, length: 0))
        view.toggleFold(at: 0)
        view.setSelectedRange(selection)
        #expect(view.folds.hidden.isEmpty)
        #expect(view.folds.folded.isEmpty)
    }

    @Test func pastedParagraphsShowAndAPastedHeadingLeavesTheFoldOfOneWithTheSameText() {
        // Storage "Top\nA\norig\nZ\nz": A starts at 4, "orig" at 6.
        let view = editor("Top\n\n# A\n\norig\n\n# Z\n\nz")
        view.setSelectedRange(NSRange(location: 5, length: 0))
        view.toggleFold(at: 4)
        view.setSelectedRange(NSRange(location: 0, length: 0))
        let board = NSPasteboard(name: NSPasteboard.Name(UUID().uuidString))
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setString("# A\n\nPASTED\n\n# M", forType: .string)
        #expect(view.pasteMarkdown(from: board))
        let string = view.string as NSString
        let original = string.range(of: "orig").location
        #expect(string.range(of: "PASTED").location < original)
        #expect(view.folds.hidden == [original])
        #expect(view.folds.folded == ["1:A"])
        view.insertText("", replacementRange: NSRange(location: 0, length: string.range(of: "Top").location))
        #expect(view.string == "Top\nA\norig\nZ\nz")
        #expect(view.folds.hidden == [6])
        #expect(view.folds.folded == ["0:A"])
    }
}

extension HeadingFoldEditorTests {
    /// Deleting the same-title section just above a folded heading, or adding a same-title heading line just above it,
    /// ends right at the folded heading, whose paragraph is read again with the edit's; the fold stays on that heading,
    /// and putting the text back keeps it there.
    @Test(arguments: ["deleteSectionAbove", "insertHeadingAbove"])
    func aFoldStaysOnItsHeadingWhenASameTitleHeadingRightAboveItComesOrGoes(edit: String) {
        // Storage "Top\nP\nP1 body\nP\nP2 body\nP\nP3 body": the middle P starts at 14, its body at 16.
        let view = editor("Top\n\n# P\n\nP1 body\n\n# P\n\nP2 body\n\n# P\n\nP3 body")
        let original = view.string
        view.setSelectedRange(NSRange(location: 0, length: 0))
        view.toggleFold(at: 14)
        let edited: NSRange
        let removed: NSAttributedString
        if edit == "deleteSectionAbove" {
            edited = NSRange(location: 4, length: 0)
            removed = view.textStorage!.attributedSubstring(from: NSRange(location: 4, length: 10))
            view.setSelectedRange(NSRange(location: 4, length: 10))
            view.deleteBackward(nil)
            #expect(view.string == "Top\nP\nP2 body\nP\nP3 body")
            #expect(view.folds.folded == ["0:P"])
            #expect(view.folds.hidden == [6])
        } else {
            // A line typed at the start of a heading takes the heading's style.
            edited = NSRange(location: 14, length: 2)
            removed = NSAttributedString()
            view.setSelectedRange(NSRange(location: 14, length: 0))
            view.insertText("P\n", replacementRange: view.selectedRange())
            #expect(view.string == "Top\nP\nP1 body\nP\nP\nP2 body\nP\nP3 body")
            #expect(view.folds.folded == ["2:P"])
            #expect(view.folds.hidden == [18])
        }
        // Undo's storage edit, replayed by hand: NSTextView's undo calls no `didChangeText` in a unit test.
        #expect(view.shouldChangeText(in: edited, replacementString: removed.string))
        view.textStorage!.replaceCharacters(in: edited, with: removed)
        view.didChangeText()
        #expect(view.string == original)
        #expect(view.folds.folded == ["1:P"])
        #expect(view.folds.hidden == [16])
    }

    /// A fold carried to its heading's new key shows that key's chevron, even where the heading now starts at a
    /// paragraph the fold hid before the edit.
    @Test func aFoldCarriedToANewKeyShowsItsChevronTurnedRight() throws {
        // Storage "Top\nP\nP1 body\nP\nP2 body\nP\nP3 body": the middle P starts at 14, its body at 16.
        let view = editor("Top\n\n# P\n\nP1 body\n\n# P\n\nP2 body\n\n# P\n\nP3 body")
        view.textLayoutManager!.textViewportLayoutController.layoutViewport()
        view.positionChevrons()
        view.setSelectedRange(NSRange(location: 0, length: 0))
        view.toggleFold(at: 14)
        view.setSelectedRange(NSRange(location: 14, length: 0))
        view.insertText("P\n", replacementRange: view.selectedRange())
        #expect(view.folds.hidden == [18])
        let chevron = try #require(view.folds.views["2:P"])
        // The chevron animates its fade and turn; under a loaded test run that can take longer than the 0.2 s.
        let deadline = Date().addingTimeInterval(3)
        while chevron.alphaValue != 1 || chevron.angle != -90, Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        #expect(chevron.alphaValue == 1)
        #expect(chevron.angle == -90)
    }

    /// The hidden paragraphs `range` touches.
    private func hidden(in range: NSRange, of view: NotesTextView) -> [Int] {
        var starts: [Int] = []
        let string = view.string as NSString
        string.enumerateSubstrings(in: string.paragraphRange(for: range), options: .byParagraphs) { _, para, _, _ in
            if view.folds.hidden.contains(para.location) { starts.append(para.location) }
        }
        return starts
    }

    @Test func noEditOrSelectionTouchesHiddenTextAndFoldsMatchAFullRead() {
        let view = editor("# A\n\none\n\n## B\n\ntwo\n\n# A\n\nthree\n\n### C\n\nfour")
        let board = NSPasteboard(name: NSPasteboard.Name(UUID().uuidString))
        defer { board.releaseGlobally() }
        var seed: UInt64 = 137
        func random(_ bound: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(max(bound, 1)))
        }
        let pastes = [
            "# K\n\nk body\n\n## L\n\nl body", "# P\n\nplain\n\n# A", "## B\n\nx\n\n## B", "# A\n\nPASTED\n\n# M"
        ]
        let pieces = ["x", "\n", "# ", "ab\ncd", ""]
        for step in 0..<600 {
            let length = (view.string as NSString).length
            let location = random(length + 1)
            let kind = random(5)
            view.setSelectedRange(NSRange(location: location, length: random(min(5, length - location) + 1)))
            let selection = view.selectedRange()
            switch kind {
            case 0: view.toggleHeading(random(3) + 1)
            case 1:
                board.clearContents()
                board.setString(pastes[random(pastes.count)], forType: .string)
                #expect(view.pasteMarkdown(from: board))
            case 2: view.deleteBackward(nil)
            case 3:
                let headings = view.folds.keys.keys.sorted()
                if !headings.isEmpty { view.toggleFold(at: headings[random(headings.count)]) }
            default: view.insertText(pieces[random(pieces.count)], replacementRange: selection)
            }
            if kind == 1 || kind == 4 {
                let added = view.string.utf16.count - length
                let edited = NSRange(location: selection.location, length: selection.length + added)
                #expect(hidden(in: edited, of: view).isEmpty, "step \(step): edited text hidden")
            }
            #expect(view.selectedRanges.allSatisfy { hidden(in: $0.rangeValue, of: view).isEmpty }, "step \(step)")
            let fresh = NotesTextView()
            fresh.textStorage!.setAttributedString(view.textStorage!)
            fresh.resetFolds(view.folds.folded)
            fresh.setSelectedRange(NSRange(location: 0, length: 0))
            fresh.updateFolds()
            #expect(view.folds.starts == fresh.folds.starts, "step \(step)")
            #expect(view.folds.keys == fresh.folds.keys, "step \(step)")
            #expect(view.folds.hidden == fresh.folds.hidden, "step \(step)")
            if view.folds.starts != fresh.folds.starts || view.folds.hidden != fresh.folds.hidden { return }
            if (view.string as NSString).length > 2000 {
                view.textStorage!.setAttributedString(Bridge.fromMarkdown("# A\n\none\n\n## B\n\ntwo", zoom: 1))
                view.updateFolds()
            }
        }
    }
}
