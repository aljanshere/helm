import AppKit
import NotesCore
import Testing
@testable import NotesUI

/// Editor shortcuts, input rules, Enter/Backspace and the keymap.
@MainActor
struct EditorCommandsTests {
    let store: NoteStore

    init() throws {
        let repository = NotesRepository(db: try NotesCore.Database.inMemory())
        _ = try repository.insert(text: "a")
        store = NoteStore(repository: repository)
        try store.loadWindowData(noteId: nil)
    }

    // MARK: - Shortcuts (the window keymap passes them on, the text view handles them)

    @Test(arguments: [
        (MarkFormat.bold, Key.b, [Modifier.command]), (.italic, .i, [.command]), (.underline, .u, [.command]),
        (.code, .e, [.command]), (.strike, .s, [.shift, .command])
    ])
    func markShortcutTogglesSelection(_ mark: MarkFormat, _ key: Key, _ modifiers: [Modifier]) {
        let view = editor("hello", select: NSRange(location: 0, length: 5))
        press(view, key, modifiers)
        #expect(view.isActive(mark))
        press(view, key, modifiers)
        #expect(!view.isActive(mark))
    }

    @Test(arguments: [(1, Key.digit1), (2, .digit2), (3, .digit3), (4, .digit4), (5, .digit5), (6, .digit6)])
    func headingShortcutToggles(_ level: Int, _ key: Key) {
        let view = editor("hello", select: NSRange(location: 1, length: 0))
        press(view, key, [.option, .command])
        #expect(view.currentBlock == .heading(level))
        press(view, key, [.option, .command])
        #expect(view.currentBlock == .paragraph)
    }

    @Test func boldAppliesToWholeSelectionUnlessAllBold() {
        let view = editor("hello", select: NSRange(location: 0, length: 2))
        view.toggleMark(.bold)
        #expect(markdown(view) == "**he**llo")
        view.setSelectedRange(NSRange(location: 0, length: 5))
        view.toggleMark(.bold)
        #expect(markdown(view) == "**hello**")
        view.toggleMark(.bold)
        #expect(markdown(view) == "hello")
    }

    @Test func boldAtCaretAppliesToTypedText() {
        let view = editor("a", select: NSRange(location: 1, length: 0))
        view.toggleMark(.bold)
        #expect(view.isActive(.bold))
        type(view, "b")
        #expect(markdown(view) == "a**b**")
    }

    @Test func blockToggles() {
        let view = editor("a\n\nb", select: NSRange(location: 0, length: 3))
        view.toggleCodeBlock()
        #expect(markdown(view) == "```\na\nb\n```")
        view.toggleCodeBlock()
        #expect(markdown(view) == "a\n\nb")
        view.toggleBlockquote()
        #expect(markdown(view) == "> a\n>\n> b")
        view.toggleList(.task)
        #expect(markdown(view) == "- [ ] a\n- [ ] b")
        view.toggleList(.task)
        #expect(markdown(view) == "a\n\nb")
    }

    // MARK: - Markdown while typing

    @Test(arguments: [
        ("# ", "# x"), ("## ", "## x"), ("### ", "### x"), ("- ", "- x"), ("* ", "- x"), ("1. ", "1. x"),
        ("- [ ] ", "- [ ] x"), ("[x] ", "- [x] x"), ("> ", "> x"), ("```js ", "```js\nx\n```")
    ])
    func inputRuleConvertsParagraph(_ prefix: String, _ expected: String) {
        let view = editor("", select: NSRange(location: 0, length: 0))
        type(view, prefix + "x")
        #expect(markdown(view) == expected)
    }

    @Test func inputRuleKeepsTextAfterCaret() {
        let view = editor("Welcome", select: NSRange(location: 0, length: 0))
        type(view, "# ")
        #expect(markdown(view) == "# Welcome")
        #expect(view.selectedRange() == NSRange(location: 0, length: 0))
    }

    @Test func noInputRulesInCodeBlocks() {
        let view = editor("```\ncode\n```", select: NSRange(location: 0, length: 0))
        type(view, "# ")
        #expect(markdown(view) == "```\n# code\n```")
    }

    // MARK: - Enter / Backspace

    @Test func enterOnEmptyBulletEndsList() {
        let view = editor("- one", select: NSRange(location: 3, length: 0))
        view.insertNewline(nil)
        view.insertNewline(nil)
        type(view, "x")
        #expect(markdown(view) == "- one\n\nx")
    }

    @Test func enterAfterCheckedTaskStartsUncheckedTask() {
        let view = editor("- [x] done", select: NSRange(location: 4, length: 0))
        view.insertNewline(nil)
        type(view, "y")
        #expect(markdown(view) == "- [x] done\n- [ ] y")
    }

    @Test func enterInCodeBlockAddsLineAndShiftEnterLeavesIt() {
        let view = editor("```\na\n```\n\nafter", select: NSRange(location: 1, length: 0))
        view.insertNewline(nil)
        type(view, "b")
        #expect(markdown(view) == "```\na\nb\n```\n\nafter")
        view.setSelectedRange(NSRange(location: 0, length: 0))
        press(view, .enter, [.shift])
        type(view, "x")
        #expect(markdown(view) == "```\na\nb\n```\n\nx\n\nafter")
    }

    @Test(arguments: ["- one", "1. one", "- [ ] one", "> one"])
    func backspaceAtItemStartMakesParagraph(_ markdown: String) {
        let view = editor(markdown, select: NSRange(location: 0, length: 0))
        view.deleteBackward(nil)
        #expect(self.markdown(view) == "one")
    }

    /// The block change is part of the Enter edit, so the one change notification sees (and saves) the final text.
    @Test func headingEnterNotifiesOnceWithFinalBlocks() {
        let view = editor("# Title\n\nbody", select: NSRange(location: 5, length: 0))
        let recorder = ChangeRecorder()
        view.delegate = recorder
        view.insertNewline(nil)
        #expect(recorder.markdowns.count == 1)
        #expect(recorder.markdowns.last == markdown(view))
        #expect(view.currentBlock == .paragraph)
    }

    @Test(arguments: ["```", "```swift"])
    func fenceEnterMakesCodeBlock(_ fence: String) {
        let view = editor("", select: NSRange(location: 0, length: 0))
        type(view, fence)
        view.insertNewline(nil)
        type(view, "x")
        #expect(markdown(view) == fence + "\nx\n```")
    }

    @Test func ruleEnterMakesRuleAndParagraph() {
        let view = editor("", select: NSRange(location: 0, length: 0))
        type(view, "---")
        view.insertNewline(nil)
        type(view, "x")
        #expect(markdown(view) == "---\n\nx")
    }

    // MARK: - Keymap

    @Test func keymapRunsWindowBindingsAndFallsThrough() {
        let view = editor("hello", select: NSRange(location: 0, length: 0))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [], backing: .buffered, defer: true
        )
        window.contentView = view
        window.makeFirstResponder(view)
        var opened: [String] = []
        var escaped = false
        var context = KeymapContext(store: store, window: window)
        context.onOpenPanel = { opened.append($0) }
        context.onEscape = { escaped = true }
        #expect(Keymap.handle(event(.digit8, [.shift, .command]), context))
        #expect(view.currentBlock == .bullet(indent: 0))
        #expect(Keymap.handle(event(.k, [.command]), context))
        #expect(Keymap.handle(event(.comma, [.shift, .command]), context))
        #expect(opened == ["root", "format"])
        #expect(Keymap.handle(event(.escape, []), context))
        #expect(escaped)
        // No pinned note behind ⌘1, and ⌘B belongs to the text view.
        #expect(!Keymap.handle(event(.digit1, [.command]), context))
        #expect(!Keymap.handle(event(.b, [.command]), context))
    }

    @Test func storeGetsEditsOnlyAfterCommit() {
        let coordinator = NotesEditor.Coordinator(store: store)
        let view = NotesTextView()
        view.delegate = coordinator
        coordinator.textView = view
        coordinator.load(store.currentNote)
        type(view, "b")
        #expect(!store.hasPendingEdit())
        store.commitEditorEdit()
        #expect(store.hasPendingEdit())
    }

    @Test func everyActionIconIsAnSFSymbol() {
        let ctx = ActionContext(
            note: ("a", 1), isPreviewingDeletedNote: false, hasSelection: false, isInList: false,
            canNavigateBack: false, canNavigateForward: false, isWindowAutoSizeEnabled: true, zoom: 1
        )
        var ctxUnpinned = ctx
        ctxUnpinned.note = ("a", nil)
        let menus = ["root", "copy-note-as", "export", "format", "format-heading"].map { actionMenu($0, ctx) }
            + [actionMenu("root", ctxUnpinned)]
        let icons = Set(menus.flatMap(\.sections).flatMap(\.actions).map(\.icon))
        #expect(icons.filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil }.isEmpty)
    }

    // MARK: - Helpers

    private func editor(_ markdown: String, select range: NSRange) -> NotesTextView {
        let view = NotesTextView()
        view.textStorage!.setAttributedString(Bridge.fromMarkdown(markdown, zoom: 1))
        view.setSelectedRange(range)
        return view
    }

    private func markdown(_ view: NotesTextView) -> String {
        Bridge.toMarkdown(view.textStorage!)
    }

    private func type(_ view: NotesTextView, _ text: String) {
        for character in text {
            view.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
        }
    }

    private func event(_ key: Key, _ modifiers: [Modifier]) -> NSEvent {
        let flags: [Modifier: NSEvent.ModifierFlags] = [
            .control: .control, .option: .option, .shift: .shift, .command: .command
        ]
        return NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: NSEvent.ModifierFlags(modifiers.compactMap { flags[$0] }),
            timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: key.rawValue
        )!
    }

    /// The window keymap passes editor shortcuts on.
    private func press(_ view: NotesTextView, _ key: Key, _ modifiers: [Modifier]) {
        let keyEvent = event(key, modifiers)
        #expect(!Keymap.handle(keyEvent, KeymapContext(store: store, window: nil)))
        view.keyDown(with: keyEvent)
    }
}

// MARK: - Lists

extension EditorCommandsTests {
    @Test func tabIndentsAtMostOneBelowPreviousAndShiftTabStopsAtZero() {
        let view = editor("- a\n- b", select: NSRange(location: 0, length: 0))
        view.insertTab(nil)
        #expect(markdown(view) == "- a\n- b")
        view.setSelectedRange(NSRange(location: 2, length: 0))
        view.insertTab(nil)
        view.insertTab(nil)
        #expect(markdown(view) == "- a\n  - b")
        view.insertBacktab(nil)
        view.insertBacktab(nil)
        #expect(markdown(view) == "- a\n- b")
    }

    @Test func tabOutsideListInsertsNothingEvenInCode() {
        let view = editor("hello\n\n```\ncode\n```", select: NSRange(location: 0, length: 0))
        view.insertTab(nil)
        view.setSelectedRange(NSRange(location: 6, length: 0))
        view.insertTab(nil)
        #expect(markdown(view) == "hello\n\n```\ncode\n```")
    }

    @Test func tabIndentsEverySelectedItemAndShiftTabCarriesNestedItems() {
        let view = editor("- a\n- b\n- c", select: NSRange(location: 2, length: 3))
        let recorder = ChangeRecorder()
        view.delegate = recorder
        view.insertTab(nil)
        #expect(markdown(view) == "- a\n  - b\n  - c")
        #expect(recorder.markdowns.count == 1)
        view.setSelectedRange(NSRange(location: 4, length: 0))
        view.insertTab(nil)
        view.setSelectedRange(NSRange(location: 2, length: 0))
        view.insertBacktab(nil)
        #expect(markdown(view) == "- a\n- b\n  - c")
    }

    @Test func tabIndentsNewEmptyLastItem() {
        let view = editor("- a", select: NSRange(location: 1, length: 0))
        view.insertNewline(nil)
        view.insertTab(nil)
        type(view, "b")
        #expect(markdown(view) == "- a\n  - b")
    }

    @Test func moveListItemIsNoOpAtEdges() {
        let view = editor("x\n\n- a\n- b", select: NSRange(location: 2, length: 0))
        view.moveListItemUp()
        view.setSelectedRange(NSRange(location: 4, length: 0))
        view.moveListItemDown()
        #expect(markdown(view) == "x\n\n- a\n- b")
    }

    @Test func moveListItemSwapsWithNeighbourAndKeepsCaret() {
        let view = editor("- a\n1. b\n- c", select: NSRange(location: 3, length: 0))
        let recorder = ChangeRecorder()
        view.delegate = recorder
        view.moveListItemUp()
        #expect(markdown(view) == "1. b\n- a\n- c")
        #expect(recorder.markdowns.count == 1)
        #expect(view.selectedRange() == NSRange(location: 1, length: 0))
        view.moveListItemDown()
        view.moveListItemDown()
        #expect(markdown(view) == "- a\n- c\n1. b")
        #expect(view.selectedRange() == NSRange(location: 5, length: 0))
    }

    /// A first child stays under its parent, with its own nested items.
    @Test func moveListItemKeepsFirstChildUnderItsParent() {
        let view = editor("- a\n  - b\n    - c", select: NSRange(location: 2, length: 0))
        let recorder = ChangeRecorder()
        view.delegate = recorder
        view.moveListItemUp()
        #expect(markdown(view) == "- a\n  - b\n    - c")
        #expect(recorder.markdowns.isEmpty)
    }

    @Test func moveListItemTakesNestedItemsAlongAsOneUndoStep() {
        let view = editor("- a\n- b\n  - c\n    - d\n- e", select: NSRange(location: 2, length: 0))
        let window = UndoWindow(UndoManager())
        window.contentView = view
        view.moveListItemUp()
        #expect(markdown(view) == "- b\n  - c\n    - d\n- a\n- e")
        #expect(view.selectedRange() == NSRange(location: 0, length: 0))
        view.moveListItemDown()
        view.moveListItemDown()
        #expect(markdown(view) == "- a\n- e\n- b\n  - c\n    - d")
        view.moveListItemDown()
        #expect(markdown(view) == "- a\n- e\n- b\n  - c\n    - d")
        window.undo.undo()
        #expect(markdown(view) == "- a\n- b\n  - c\n    - d\n- e")
    }

    @Test func moveNestedListItemStaysUnderItsParent() {
        let view = editor("- a\n  - b\n  - c\n- d", select: NSRange(location: 4, length: 0))
        view.moveListItemUp()
        #expect(markdown(view) == "- a\n  - c\n  - b\n- d")
        view.moveListItemUp()
        #expect(markdown(view) == "- a\n  - c\n  - b\n- d")
        view.setSelectedRange(NSRange(location: 4, length: 0))
        view.moveListItemDown()
        #expect(markdown(view) == "- a\n  - c\n  - b\n- d")
    }

    @Test func movedOrderedItemsAreRenumbered() {
        let view = editor("1. a\n2. b\n3. c", select: NSRange(location: 2, length: 0))
        view.moveListItemUp()
        #expect(markdown(view) == "1. b\n2. a\n3. c")
        #expect(BlockLayoutFragment.orderedNumbers(in: view.textStorage!) == [0: 1, 2: 2, 4: 3])
    }

    @Test func moveListItemRefusesSelectionMixingListAndParagraphs() {
        let view = editor("- a\n- b\n\nx", select: NSRange(location: 2, length: 3))
        view.moveListItemUp()
        #expect(markdown(view) == "- a\n- b\n\nx")
    }

    @Test func toggleListSameKindMakesParagraphsOtherKindKeepsIndent() {
        let view = editor("- a\n  - b", select: NSRange(location: 0, length: 3))
        view.toggleList(.ordered)
        #expect(markdown(view) == "1. a\n   1. b")
        view.toggleList(.ordered)
        #expect(markdown(view) == "a\n\nb")
    }

    @Test func isInListAndMoveShortcutFollowTheCaretParagraph() {
        let view = editor("- a\n- b\n\nx", select: NSRange(location: 2, length: 0))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [], backing: .buffered, defer: true
        )
        window.contentView = view
        window.makeFirstResponder(view)
        let context = KeymapContext(store: store, window: window)
        #expect(Keymap.actionContext(context).isInList)
        #expect(Keymap.handle(event(.arrowUp, [.control, .command]), context))
        #expect(markdown(view) == "- b\n- a\n\nx")
        view.setSelectedRange(NSRange(location: 4, length: 0))
        #expect(!Keymap.actionContext(context).isInList)
    }
}

private final class ChangeRecorder: NSObject, NSTextViewDelegate {
    var markdowns: [String] = []

    func textDidChange(_ notification: Notification) {
        guard let view = notification.object as? NSTextView else { return }
        markdowns.append(Bridge.toMarkdown(view.textStorage!))
    }
}
