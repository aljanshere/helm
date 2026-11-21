import AppKit
import NotesCore
import Testing
@testable import NotesUI

@MainActor
struct BottomBarTests {
    private let defaults: UserDefaults

    init() {
        let suite = "BottomBarTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
    }

    @Test func counterModeTogglesAndPersists() {
        BottomBar.toggleCounterMode(defaults)
        #expect(defaults.string(forKey: "notes-counter-mode") == "words")
        BottomBar.toggleCounterMode(defaults)
        #expect(defaults.string(forKey: "notes-counter-mode") == "characters")
        #expect(CounterMode.characters.label(characters: 1, words: 3) == "1 character")
        #expect(CounterMode.words.label(characters: 1, words: 3) == "3 words")
    }

    @Test func formatBarVisibilityTogglesAndPersists() {
        BottomBar.toggleFormatBar(defaults)
        #expect(defaults.bool(forKey: "notes-format-bar-visible"))
        BottomBar.toggleFormatBar(defaults)
        #expect(!defaults.bool(forKey: "notes-format-bar-visible"))
    }

    @Test func listIconFollowsActiveKind() {
        #expect(BottomBar.listIcon(.paragraph) == "list.bullet")
        #expect(BottomBar.listIcon(.ordered(indent: 1)) == "list.number")
        #expect(BottomBar.listIcon(.bullet(indent: 0)) == "list.bullet")
        #expect(BottomBar.listIcon(.task(indent: 0, checked: true)) == "checklist")
    }

    @Test func headingRows() {
        let rows = FormatPopover.heading.rows(marks: [], block: .heading(2))
        #expect(rows.map(\.title) == ["Heading 1", "Heading 2", "Heading 3"])
        #expect(rows.map(accessory) == [
            .init(glyphs: ["⌥", "⌘", "1"], checked: false),
            .init(glyphs: ["⌥", "⌘", "2"], checked: true),
            .init(glyphs: ["⌥", "⌘", "3"], checked: false)
        ])
    }

    @Test func formatRows() {
        let rows = FormatPopover.format.rows(marks: [.bold, .underline, .code], block: .paragraph)
        #expect(rows.map(\.title) == ["Bold", "Italic", "Strikethrough", "Underline"])
        #expect(rows.map(accessory) == [
            .init(glyphs: ["⌘", "B"], checked: true),
            .init(glyphs: ["⌘", "I"], checked: false),
            .init(glyphs: ["⇧", "⌘", "S"], checked: false),
            .init(glyphs: ["⌘", "U"], checked: true)
        ])
    }

    @Test func listRows() {
        let rows = FormatPopover.list.rows(marks: [], block: .task(indent: 1, checked: false))
        #expect(rows.map(\.title) == ["Ordered List", "Bullet List", "Task List"])
        #expect(rows.map(accessory) == [
            .init(glyphs: ["⇧", "⌘", "7"], checked: false),
            .init(glyphs: ["⇧", "⌘", "8"], checked: false),
            .init(glyphs: ["⇧", "⌘", "9"], checked: true)
        ])
    }

    @Test func editorStateReadsTheCaret() {
        let view = NotesTextView()
        view.textStorage!.setAttributedString(Bridge.fromMarkdown("- **bold** [link](https://a.b) two", zoom: 1))
        let state = EditorState()
        view.setSelectedRange(NSRange(location: 0, length: 4))
        state.updateFormatting(view)
        #expect(state.activeMarks == [.bold])
        #expect(!state.isInLink)
        #expect(state.currentBlock == .bullet(indent: 0))
        view.setSelectedRange(NSRange(location: 6, length: 2))
        state.updateFormatting(view)
        #expect(state.activeMarks.isEmpty)
        #expect(state.isInLink)
        // A selection reaching past the link is not in it.
        view.setSelectedRange(NSRange(location: 6, length: 6))
        state.updateFormatting(view)
        #expect(!state.isInLink)
    }

    @Test func editorStateCountsOnlyOnEditAndOnlyTheShownMode() {
        let view = NotesTextView()
        view.textStorage!.setAttributedString(Bridge.fromMarkdown("**bold** link two", zoom: 1))
        let state = EditorState()
        state.updateFormatting(view)
        #expect(state.characterCount == 0)
        #expect(state.wordCount == 0)
        state.update(view, defaults: defaults)
        #expect(state.characterCount == 11)
        #expect(state.wordCount == 0)
        BottomBar.toggleCounterMode(defaults)
        state.update(view, defaults: defaults)
        #expect(state.wordCount == 3)
    }

    private struct Accessory: Equatable {
        let glyphs: [String]
        let checked: Bool
    }

    private func accessory(_ row: MenuRow) -> Accessory? {
        switch row.accessory {
        case .shortcut(let glyphs): Accessory(glyphs: glyphs, checked: false)
        case .checkedShortcut(let glyphs): Accessory(glyphs: glyphs, checked: true)
        default: nil
        }
    }
}
