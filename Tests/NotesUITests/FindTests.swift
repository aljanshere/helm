import AppKit
import NotesCore
import Testing
@testable import NotesUI

/// Find/replace: kit.ts `SearchHighlight` semantics and the bar's ⌘F/Escape routing.
@MainActor
struct FindTests {
    @Test func matchesIgnoreCaseAndDiacriticsAndNeverOverlap() {
        #expect(FindController.matches(of: "cafe", in: "Café CAFE cafe") == [range(0, 4), range(5, 4), range(10, 4)])
        #expect(FindController.matches(of: "aa", in: "aaa aAAa") == [range(0, 2), range(4, 2), range(6, 2)])
        #expect(FindController.matches(of: "", in: "abc").isEmpty)
        #expect(FindController.matches(of: "x", in: "abc").isEmpty)
    }

    @Test func matchesCoverWholeGraphemeClusters() {
        #expect(FindController.matches(of: "e", in: "e\u{301}x") == [range(0, 2)])
        #expect(FindController.matches(of: "👍", in: "👍🏽👍") == [range(0, 4), range(4, 2)])
    }

    @Test func nextAndPreviousWrapAndSelectTheActiveMatch() {
        let (find, view) = controller("one two one two one")
        find.update("one")
        #expect(find.counter == "1/3")
        find.previous()
        #expect(find.counter == "3/3")
        #expect(view.selectedRange() == range(16, 3))
        find.next()
        #expect(find.counter == "1/3")
        #expect(view.selectedRange() == range(0, 3))
        find.next()
        #expect(find.counter == "2/3")
    }

    @Test func counterWithoutMatches() {
        let (find, _) = controller("abc")
        find.update("zz")
        #expect(find.counter == "0/0")
        #expect(find.activeIndex == nil)
        find.next()
        #expect(find.counter == "0/0")
    }

    @Test func sameTermKeepsTheActiveMatchAndANewOneStartsAtTheFirst() {
        let (find, _) = controller("ab ab ab")
        find.update("ab")
        find.next()
        find.update("ab")
        #expect(find.counter == "2/3")
        find.update("a")
        #expect(find.counter == "1/3")
    }

    @Test func replaceCurrentMakesTheNextMatchActive() {
        let (find, view) = controller("a1 a2 a3")
        find.update("a")
        find.next()
        find.replacement = "b"
        find.replaceCurrent()
        #expect(view.string == "a1 b2 a3")
        #expect(find.counter == "2/2")
        #expect(find.matches[find.activeIndex ?? 0] == range(6, 1))
    }

    @Test func replaceAllReplacesEveryMatchKeepingMarks() {
        let (find, view) = controller("**Cat** cat CAT dog")
        find.update("cat")
        #expect(find.matches.count == 3)
        find.replacement = "dog"
        find.replaceAll()
        #expect(Bridge.toMarkdown(view.textStorage!) == "**dog** dog dog dog")
        #expect(find.counter == "0/0")
    }

    @Test func highlightsAreRenderingAttributesClearedOnClose() {
        let (find, view) = controller("ab ab")
        find.toggle()
        find.update("ab")
        #expect(highlights(view) == [range(0, 2), range(3, 2)])
        view.invalidateAllFragments()
        #expect(highlights(view) == [range(0, 2), range(3, 2)])
        find.close()
        #expect(highlights(view).isEmpty)
        #expect(Bridge.toMarkdown(view.textStorage!) == "ab ab")
    }

    @Test func editsUnderTheOpenBarUpdateMatchesAndHighlights() throws {
        let repository = NotesRepository(db: try NotesCore.Database.inMemory())
        _ = try repository.insert(text: "ab")
        let store = NoteStore(repository: repository)
        try store.loadWindowData(noteId: nil)
        let coordinator = NotesEditor.Coordinator(store: store)
        let view = NotesTextView()
        view.delegate = coordinator
        coordinator.textView = view
        let find = FindController.shared
        find.textView = view
        defer { find.close() }
        coordinator.load(store.currentNote)
        find.toggle()
        find.update("ab")
        view.setSelectedRange(range(2, 0))
        view.insertText(" ab", replacementRange: range(NSNotFound, 0))
        #expect(find.counter == "1/2")
        #expect(highlights(view) == [range(0, 2), range(3, 2)])
    }

    @Test func toggleOpensSeededWithTheSelectionAndCloseClearsEverything() {
        let (find, view) = controller("one two")
        view.setSelectedRange(range(4, 3))
        find.toggle()
        #expect(find.isVisible)
        #expect(find.term == "two")
        #expect(find.counter == "1/1")
        find.isReplaceOpen = true
        find.replacement = "x"
        find.close()
        #expect(!find.isVisible && !find.isReplaceOpen)
        #expect(find.term.isEmpty && find.replacement.isEmpty && find.matches.isEmpty)
    }

    /// ⌘F during the close fade: SwiftUI keeps the fading bar, so its field never moves to a window again.
    @Test func reopeningFocusesTheFindFieldStillInTheWindow() {
        let (find, view) = controller("one two")
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [], backing: .buffered, defer: true
        )
        let field = NSTextField(string: "")
        window.contentView = field
        find.findField = field
        view.setSelectedRange(range(4, 3))
        find.toggle()
        #expect(field.currentEditor() != nil)
        #expect(field.stringValue == "two")
    }

    @Test func escapeInTheFindBarIsLeftToTheBar() throws {
        let repository = NotesRepository(db: try NotesCore.Database.inMemory())
        let store = NoteStore(repository: repository)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [], backing: .buffered, defer: true
        )
        let field = NSTextField(string: "")
        window.contentView = field
        let find = FindController.shared
        find.findField = field
        defer { find.findField = nil }
        var context = KeymapContext(store: store, window: window)
        var escaped = false
        context.onEscape = { escaped = true }
        let escape = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false,
            keyCode: Key.escape.rawValue
        ))
        window.makeFirstResponder(field)
        #expect(!Keymap.handle(escape, context))
        #expect(!escaped)
        window.makeFirstResponder(nil)
        #expect(Keymap.handle(escape, context))
        #expect(escaped)
    }

    // MARK: - Helpers

    private func controller(_ markdown: String) -> (FindController, NotesTextView) {
        let view = NotesTextView()
        view.textStorage!.setAttributedString(Bridge.fromMarkdown(markdown, zoom: 1))
        let find = FindController()
        find.textView = view
        return (find, view)
    }

    private func range(_ location: Int, _ length: Int) -> NSRange {
        NSRange(location: location, length: length)
    }

    /// The ranges carrying a background rendering attribute.
    private func highlights(_ view: NotesTextView) -> [NSRange] {
        guard let manager = view.textLayoutManager, let content = manager.textContentManager else { return [] }
        let start = content.documentRange.location
        var ranges: [NSRange] = []
        manager.enumerateRenderingAttributes(from: start, reverse: false) { _, attributes, textRange in
            if attributes[.backgroundColor] != nil {
                ranges.append(range(
                    content.offset(from: start, to: textRange.location),
                    content.offset(from: textRange.location, to: textRange.endLocation)
                ))
            }
            return true
        }
        return ranges
    }
}
