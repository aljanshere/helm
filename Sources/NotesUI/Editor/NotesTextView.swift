import AppKit
import NotesCore
import SwiftUI

/// TextKit 2 text view over `NotesTextStorage`; attributes are managed by the storage, not the user.
final class NotesTextView: NSTextView, @preconcurrency NSTextLayoutManagerDelegate {
    // NSTextLayoutManager holds its content manager weakly.
    private let contentStorage: NSTextContentStorage
    var folds = EditorFolds()
    var onFoldChange: (Set<String>) -> Void = { _ in }

    init() {
        let contentStorage = NSTextContentStorage()
        let layoutManager = NSTextLayoutManager()
        let container = NSTextContainer()
        container.widthTracksTextView = true
        layoutManager.textContainer = container
        contentStorage.textStorage = NotesTextStorage()
        contentStorage.addTextLayoutManager(layoutManager)
        self.contentStorage = contentStorage
        super.init(frame: .zero, textContainer: container)
        allowsUndo = true
        isContinuousSpellCheckingEnabled = true
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        drawsBackground = false
        textContainerInset = Theme.editorInset
        isVerticallyResizable = true
        autoresizingMask = .width
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        typingAttributes = typingAttributes(for: .paragraph)
        layoutManager.delegate = self
        contentStorage.delegate = self
        addTrackingArea(NSTrackingArea(rect: .zero, options: Self.foldTracking, owner: self))
        followAccent()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var zoom: Double {
        get { (textStorage as? NotesTextStorage)?.zoom ?? Zoom.default }
        set {
            (textStorage as? NotesTextStorage)?.zoom = newValue
            invalidateAllFragments()
        }
    }

    // Rich text so typing attributes follow the caret (plain-text mode freezes them), but paste/drop only
    // plain strings: foreign attributes would be presentation without semantic truth.
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        window?.acceptsMouseMovedEvents = true
    }

    /// Markdown-while-typing: the space after a line-start prefix converts the paragraph (`applyInputRule`).
    override func insertText(_ string: Any, replacementRange: NSRange) {
        if string as? String == " ", replacementRange.location == NSNotFound, applyInputRule() { return }
        super.insertText(string, replacementRange: replacementRange)
    }

    /// Enter: a fence or `---` line converts (`applyEnterInputRule`); an empty list or quote item becomes a paragraph;
    /// the end of a heading starts a paragraph; a checked task continues unchecked; otherwise the new
    /// paragraph keeps the block it was split from.
    override func insertNewline(_ sender: Any?) {
        if applyEnterInputRule() { return }
        let caret = selectedRange()
        let block = currentBlock
        if isCaretInEmptyParagraph, block.listFormat != nil || block == .quote {
            return setBlock(.paragraph, in: (string as NSString).paragraphRange(for: caret))
        }
        let next: BlockAttr? = switch block {
        case .heading where caret.length == 0 && caret.location == contentEnd(of: caret.location): .paragraph
        case let .task(indent, true) where caret.length == 0: .task(indent: indent, checked: false)
        default: nil
        }
        guard let next else { return super.insertNewline(sender) }
        splitParagraph(at: caret.location, next: next)
    }

    /// Backspace at the start of a list or quote item turns it into a paragraph instead of joining.
    override func deleteBackward(_ sender: Any?) {
        let block = currentBlock
        guard isCaretAtParagraphStart, block.listFormat != nil || block == .quote else {
            return super.deleteBackward(sender)
        }
        setBlock(.paragraph, in: (string as NSString).paragraphRange(for: selectedRange()))
    }

    /// Tab/⇧Tab indent/dedent the selected list items; elsewhere, code blocks included, Tab inserts nothing.
    override func insertTab(_ sender: Any?) {
        indentListItems()
    }

    override func insertBacktab(_ sender: Any?) {
        dedentListItems()
    }

    /// Editor-level shortcuts: emoji keys, marks, headings 1–6, ⇧↩/⌘↩ out of code.
    override func keyDown(with event: NSEvent) {
        guard !hasMarkedText() else { return super.keyDown(with: event) }
        if EmojiSuggestions.shared.handle(event) { return }
        if let mark = MarkFormat.allCases.first(where: { $0.shortcut.matches(event) }) { return toggleMark(mark) }
        if let index = headingShortcuts.firstIndex(where: { $0.matches(event) }) { return toggleHeading(index + 1) }
        if event.keyCode == Key.enter.rawValue, !event.shortcutModifiers.isDisjoint(with: [.shift, .command]),
           case .code = currentBlock {
            return exitCodeBlock()
        }
        super.keyDown(with: event)
    }

    /// An edit starts here; what changed before it (a note load) was laid out from scratch and needs no re-creation,
    /// but its paragraphs are read again for folds before the edit, so `didChangeText` updates them around the edit
    /// only and a heading after it keeps its fold.
    override func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?) -> Bool {
        if (textStorage as? NotesTextStorage)?.takeEditedRange() != nil { updateFolds() }
        folds.isEditing = true
        return super.shouldChangeText(in: affectedCharRange, replacementString: replacementString)
    }

    /// TextKit re-creates only the edited paragraphs' fragments; ordered numbers and code/quote joins depend on their
    /// neighbours, so the whole run of decorated and empty paragraphs around the edit is re-created, plus one
    /// paragraph each side (numbering continues across empty paragraphs and restarts at any other undecorated one).
    override func didChangeText() {
        super.didChangeText()
        let edited = (textStorage as? NotesTextStorage)?.takeEditedRange()
        updateFolds(edited: edited, revealing: edited.map { [$0] } ?? [])
        guard let storage = textStorage as? NotesTextStorage, let edited else { return }
        let string = string as NSString
        let continues = { (paragraph: NSRange) -> Bool in
            let block = storage.attribute(.noteBlock, at: paragraph.location, effectiveRange: nil) as? BlockAttr
            return block.map(BlockLayoutFragment.decorates) ?? false
                || block == .paragraph && self.contentEnd(of: paragraph.location) == paragraph.location
        }
        var run = string.paragraphRange(for: edited)
        while run.location > 0 {
            let previous = string.paragraphRange(for: NSRange(location: run.location - 1, length: 0))
            run = NSUnionRange(previous, run)
            if !continues(previous) { break }
        }
        while NSMaxRange(run) < string.length {
            let next = string.paragraphRange(for: NSRange(location: NSMaxRange(run), length: 0))
            run = NSUnionRange(run, next)
            if !continues(next) { break }
        }
        let document = contentStorage.documentRange.location
        guard let start = contentStorage.location(document, offsetBy: run.location),
              let end = contentStorage.location(start, offsetBy: run.length),
              let range = NSTextRange(location: start, end: end)
        else { return }
        recreateFragments(in: range)
    }

    /// Fragments bake in the zoom scale; a zoom change re-creates all of them.
    func invalidateAllFragments() {
        recreateFragments(in: contentStorage.documentRange)
    }

    private func recreateFragments(in range: NSTextRange) {
        contentStorage.performEditingTransaction {
            contentStorage.recordEditAction(in: range, newTextRange: range)
        }
        needsDisplay = true
    }

    /// A click in a task's gutter toggles its checkbox instead of moving the caret; a click on a link: `clickLink`.
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let heading = chevronHit(point) { return toggleFold(at: heading) }
        guard !toggleTask(at: point), !clickLink(event) else { return }
        super.mouseDown(with: event)
    }

    /// Toggles the task whose gutter contains `point` (view coordinates) as one undoable edit; false if none does.
    func toggleTask(at point: NSPoint) -> Bool {
        let point = CGPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        // After an edit, fragments not yet re-laid out sit at estimated positions, so the hit would land on the wrong
        // paragraph; lay out what is on screen first.
        textLayoutManager?.textViewportLayoutController.layoutViewport()
        guard let textStorage,
              let fragment = textLayoutManager?.textLayoutFragment(for: point) as? BlockLayoutFragment,
              case let .task(indent, checked) = fragment.block,
              fragment.gutterRect.offsetBy(dx: fragment.layoutFragmentFrame.minX, dy: fragment.layoutFragmentFrame.minY)
                  .contains(point)
        else { return false }
        let start = contentStorage.offset(
            from: contentStorage.documentRange.location, to: fragment.rangeInElement.location
        )
        let paragraph = (string as NSString).paragraphRange(for: NSRange(location: start, length: 0))
        guard shouldChangeText(in: paragraph, replacementString: nil) else { return true }
        textStorage.addAttribute(.noteBlock, value: BlockAttr.task(indent: indent, checked: !checked), range: paragraph)
        didChangeText()
        return true
    }

    /// Decorated blocks get a `BlockLayoutFragment`, told its ordered number and whether its block continues from
    /// the previous paragraph or into the next.
    func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        let start = contentStorage.offset(from: contentStorage.documentRange.location, to: location)
        let blockAt = { (location: Int) in self.textStorage?.attribute(.noteBlock, at: location, effectiveRange: nil) }
        guard let textStorage = textStorage as? NotesTextStorage, start < textStorage.length,
              let block = blockAt(start) as? BlockAttr, BlockLayoutFragment.decorates(block)
        else { return NSTextLayoutFragment(textElement: textElement, range: textElement.elementRange) }
        let paragraph = (string as NSString).paragraphRange(for: NSRange(location: start, length: 0))
        let end = NSMaxRange(paragraph)
        let number = if case .ordered = block { textStorage.orderedNumbers[paragraph.location] ?? 1 } else { 0 }
        return BlockLayoutFragment(
            textElement: textElement, block: block, number: number,
            joinsPrevious: start > 0 && blockAt(start - 1) as? BlockAttr == block,
            joinsNext: end < textStorage.length && blockAt(end) as? BlockAttr == block,
            scale: CGFloat(zoom)
        )
    }

    override func setSelectedRanges(
        _ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting stillSelectingFlag: Bool
    ) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        needsDisplay = true
        // A selection moved into a fold (find, undo) opens it; mid-edit, `didChangeText` does that after the edit.
        if !folds.hidden.isEmpty, !folds.isEditing, textStorage?.editedMask.isEmpty ?? false,
           folds.paragraphs(of: ranges.map(\.rangeValue)).contains(where: { folds.hidden.contains(folds.starts[$0]) }) {
            updateFolds()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        drawEmptyLastItemMarker()
        positionChevrons()
        guard let placeholder, let line = caretLineRect() else { return }
        var attributes = typingAttributes
        attributes[.foregroundColor] = NSColor.tertiaryLabelColor
        (placeholder as NSString).draw(at: line.origin, withAttributes: attributes)
    }

    /// "Start writing…" for an empty note; "Heading N" for an empty heading paragraph at the caret.
    private var placeholder: String? {
        if string.isEmpty { return "Start writing…" }
        let caret = selectedRange()
        let paragraph = (string as NSString).paragraphRange(for: caret)
        guard caret.length == 0, paragraph.location == contentEnd(of: caret.location),
              case let .heading(level) = typingAttributes[.noteBlock] as? BlockAttr
        else { return nil }
        return "Heading \(level)"
    }

    func contentEnd(of location: Int) -> Int {
        var end = 0
        (string as NSString).getParagraphStart(
            nil, end: nil, contentsEnd: &end, for: NSRange(location: location, length: 0)
        )
        return end
    }

    func typingAttributes(for block: BlockAttr) -> [NSAttributedString.Key: Any] {
        Styler.attributes(block: block, inline: [:], zoom: zoom).merging([.noteBlock: block]) { $1 }
    }
}

/// Hosts `NotesTextView` and syncs it with `NoteStore`: markdown in on note change, markdown out on edit.
struct NotesEditor: NSViewRepresentable {
    /// Title area above, bottom bar below; the text scrolls underneath both.
    static let chromeInsets = NSEdgeInsets(top: 80, left: 0, bottom: 72, right: 0)

    let store: NoteStore
    /// A fold changes the text's height without an edit, so the window refits on it too.
    var onFold: () -> Void = {}

    func makeCoordinator() -> Coordinator {
        Coordinator(store: store)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = NotesTextView()
        textView.delegate = context.coordinator
        let scrollView = Self.scrollView(for: textView)
        let coordinator = context.coordinator
        coordinator.textView = textView
        textView.onFoldChange = { [weak coordinator, onFold] in
            coordinator?.saveFolds($0)
            onFold()
        }
        FindController.shared.textView = textView
        store.onReloadContent = { [weak coordinator] note in coordinator?.load(note) }
        coordinator.load(store.currentNote)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        Self.apply(context.environment, to: scrollView)
        guard store.currentNote?.id != context.coordinator.noteId else { return }
        context.coordinator.load(store.currentNote)
    }

    /// Vertical overlay scroller only; its travel stays between the chrome insets.
    static func scrollView(for textView: NotesTextView) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.horizontalScrollElasticity = .none
        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true
        scrollView.automaticallyAdjustsContentInsets = false
        // The scrollers follow contentInsets already; matching scrollerInsets would inset them twice.
        scrollView.contentInsets = chromeInsets
        scrollView.documentView = textView
        return scrollView
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        let store: NoteStore
        weak var textView: NotesTextView?
        private(set) var noteId: String?
        private var isLoading = false
        /// Serialising on every keystroke is wasted work: the edit reaches the store after a pause or on commit.
        private var pendingSave: Task<Void, Never>?

        init(store: NoteStore) {
            self.store = store
            super.init()
            NotificationCenter.default.addObserver(
                self, selector: #selector(commitEdit), name: .commitEditorEdit, object: store
            )
        }

        /// Replaces the content without emitting updates, then restores the caret.
        func load(_ note: Note?) {
            commitEdit()
            guard let textView, let textStorage = textView.textStorage else { return }
            isLoading = true
            defer { isLoading = false }
            noteId = note?.id
            textView.resetFolds(Set(note.flatMap { Self.collapsedHeadings()[$0.id] } ?? []))
            textStorage.setAttributedString(Bridge.fromMarkdown(note?.text ?? "", zoom: textView.zoom))
            // An empty note has no text to take typing attributes from; it must not keep the last note's.
            textView.typingAttributes = textView.typingAttributes(for: .paragraph)
            let caret = min(max(note?.caretPosition ?? 0, 0), textStorage.length)
            textView.setSelectedRange(NSRange(location: caret, length: 0))
            // After the caret: the last note's selection must not open this note's folds.
            textView.updateFolds()
            textView.undoManager?.removeAllActions()
            EditorState.shared.update(textView)
            EmojiSuggestions.shared.update(textView)
            FindController.shared.refresh()
        }

        func textDidChange(_ notification: Notification) {
            guard !isLoading, noteId != nil else { return }
            pendingSave?.cancel()
            pendingSave = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                self?.commitEdit()
            }
            if let textView { EditorState.shared.update(textView) }
            FindController.shared.refresh()
        }

        /// Hands the pending edit, if any, to the store.
        @objc func commitEdit() {
            guard let pending = pendingSave, let noteId, let textView, let textStorage = textView.textStorage else {
                return
            }
            pending.cancel()
            pendingSave = nil
            store.updateNote(
                noteId, text: Bridge.toMarkdown(textStorage), title: MarkdownSerializer.firstLine(of: textView.string)
            )
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isLoading, let noteId, let textView else { return }
            store.updateCaret(noteId, position: textView.selectedRange().location)
            EditorState.shared.updateFormatting(textView)
            EmojiSuggestions.shared.update(textView)
        }

        /// A mark toggled at the caret changes only the typing attributes, which apply after this returns.
        func textView(
            _ textView: NSTextView, shouldChangeTypingAttributes _: [String: Any],
            toAttributes attributes: [NSAttributedString.Key: Any]
        ) -> [NSAttributedString.Key: Any] {
            Task { [weak self] in
                if let textView = self?.textView { EditorState.shared.updateFormatting(textView) }
            }
            return attributes
        }
    }
}
