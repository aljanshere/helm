import AppKit
import NotesCore
import Testing
@testable import NotesUI

@MainActor
struct TypingAttributesTests {
    /// Paragraph-start typing must inherit that paragraph's block, not the previous paragraph's newline.
    @Test func typingAttributesFollowCaretParagraph() {
        let view = NotesTextView()
        view.textStorage!.setAttributedString(Bridge.fromMarkdown("- one\n\n# Head\n\nbody", zoom: 1))
        let expected: [(Int, BlockAttr)] = [(3, .bullet(indent: 0)), (4, .heading(1)), (9, .paragraph)]
        for (caret, block) in expected {
            view.setSelectedRange(NSRange(location: caret, length: 0))
            #expect(view.typingAttributes[.noteBlock] as? BlockAttr == block)
        }
    }

    /// A new (empty) note must not inherit the previous note's heading or marks; a non-empty one follows its text.
    @Test func loadingANoteResetsTypingAttributes() throws {
        let repository = NotesRepository(db: try NotesCore.Database.inMemory())
        let coordinator = NotesEditor.Coordinator(store: NoteStore(repository: repository))
        let view = NotesTextView()
        coordinator.textView = view
        coordinator.load(try repository.insert(text: "# Title"))
        #expect(view.typingAttributes[.noteBlock] as? BlockAttr == .heading(1))
        view.toggleMark(.bold)
        coordinator.load(try repository.insert(text: ""))
        #expect(view.typingAttributes[.noteBlock] as? BlockAttr == .paragraph)
        #expect(view.typingAttributes[.noteBold] == nil)
        #expect((view.typingAttributes[.font] as? NSFont)?.pointSize == Theme.bodySize)
        coordinator.load(try repository.insert(text: "# Head"))
        #expect(view.typingAttributes[.noteBlock] as? BlockAttr == .heading(1))
    }
}
