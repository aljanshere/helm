import AppKit
import NotesCore
import SwiftUI
import Testing
@testable import NotesUI

@MainActor
struct BottomBarTests {
    private let defaults: UserDefaults

    init() {
        // A path as the suite name keeps the plist in the temp folder, not in ~/Library/Preferences.
        let suite = FileManager.default.temporaryDirectory.appending(path: "BottomBarTests-\(UUID().uuidString)").path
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
        #expect(BottomBar.listIcon(.paragraph) == "checklist")
        #expect(BottomBar.listIcon(.ordered(indent: 1)) == "list.number")
        #expect(BottomBar.listIcon(.bullet(indent: 0)) == "list.bullet")
        #expect(BottomBar.listIcon(.task(indent: 0, checked: true)) == "checklist")
    }

    @Test func shareGlyphInkIsCenteredInItsButton() throws {
        let renderer = ImageRenderer(content: BottomBar.shareGlyph.foregroundStyle(.black))
        renderer.scale = 8
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        var columns: [Int] = []
        var rows: [Int] = []
        for row in 0..<bitmap.pixelsHigh {
            for column in 0..<bitmap.pixelsWide where bitmap.colorAt(x: column, y: row)!.alphaComponent > 0.5 {
                columns.append(column)
                rows.append(row)
            }
        }
        let scale = CGFloat(bitmap.pixelsWide) / NotesChrome.size
        let centerX = CGFloat(try #require(columns.min()) + columns.max()! + 1) / 2 / scale
        let centerY = CGFloat(try #require(rows.min()) + rows.max()! + 1) / 2 / scale
        #expect(abs(centerX - NotesChrome.size / 2) <= 0.25)
        #expect(abs(centerY - NotesChrome.size / 2) <= 0.25)
    }

    @Test func headingItems() {
        let items = FormatMenu.heading.items(marks: [], block: .heading(2))
        #expect(items.map(\.title) == (1...6).map { "Heading \($0)" })
        #expect(items.map(\.icon) == (1...6).map { "\($0).square" })
        #expect(items.map(\.shortcut.displayString) == (1...6).map { "⌥⌘\($0)" })
        #expect(items.map(\.checked) == [false, true, false, false, false, false])
    }

    @Test func formatItems() {
        let items = FormatMenu.format.items(marks: [.bold, .underline, .code], block: .paragraph)
        #expect(items.map(\.title) == ["Bold", "Italic", "Strikethrough", "Underline"])
        #expect(items.map(\.shortcut.displayString) == ["⌘B", "⌘I", "⇧⌘S", "⌘U"])
        #expect(items.map(\.checked) == [true, false, false, true])
    }

    @Test func listItems() {
        let items = FormatMenu.list.items(marks: [], block: .task(indent: 1, checked: false))
        #expect(items.map(\.title) == ["Ordered List", "Bullet List", "Task List"])
        #expect(items.map(\.shortcut.displayString) == ["⇧⌘7", "⇧⌘8", "⇧⌘9"])
        #expect(items.map(\.checked) == [false, false, true])
    }

    @Test func menuKeyEquivalentsMatchTheShortcuts() {
        let bold = Shortcut.bold.keyboardShortcut
        #expect(bold.key == KeyEquivalent("b"))
        #expect(bold.modifiers == .command)
        let heading = Shortcut.heading4.keyboardShortcut
        #expect(heading.key == KeyEquivalent("4"))
        #expect(heading.modifiers == [.option, .command])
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
}
