import AppKit
import os
import NotesCore

private let log = Logger(subsystem: "Notes", category: "Keymap")

extension NSEvent {
    var shortcutModifiers: Set<Modifier> {
        let flags: [(NSEvent.ModifierFlags, Modifier)] = [
            (.control, .control), (.option, .option), (.shift, .shift), (.command, .command)
        ]
        return Set(flags.filter { modifierFlags.contains($0.0) }.map(\.1))
    }
}

extension Shortcut {
    func matches(_ event: NSEvent) -> Bool {
        matches(keyCode: event.keyCode, modifiers: event.shortcutModifiers)
    }
}

/// What the keymap acts on; the closures are the notes window's (panels and find bar arrive in later tasks).
@MainActor
public struct KeymapContext {
    public let store: NoteStore
    public weak var window: NSWindow?
    public var onEscape: () -> Void = {}
    /// Read on each Escape, as the setting can change while the window is open.
    public var escapeBehavior: () -> EscapeBehavior = { .closesWindow }
    /// Escape with the `losesFocus` setting.
    public var onResignFocus: () -> Void = {}
    /// `root`, `browse`, or a submenu id from `actionMenu`.
    public var onOpenPanel: (String) -> Void = { _ in }
    /// ⌘F: commands.ts `toggleFind`.
    public var onFind: () -> Void = { FindController.shared.toggle() }
    public var onToggleFormatBar: () -> Void = { BottomBar.toggleFormatBar() }
    public var onLink: () -> Void = { LinkPopover.shared.open() }
    /// Action ids the keymap does not run itself (copy/export, zoom, settings, auto-size).
    public var onAction: (String) -> Void = { _ in }

    public init(store: NoteStore, window: NSWindow?) {
        self.store = store
        self.window = window
    }

    var editor: NotesTextView? {
        window?.firstResponder as? NotesTextView
    }
}

/// Port of the Tauri clone's keymap.ts: the notes window's fixed bindings, then the action panel's shortcuts.
/// Editor-only shortcuts (marks, headings) are not here but in `NotesTextView.keyDown`, as in tiptap.
@MainActor
public enum Keymap {
    public static func handle(_ event: NSEvent, _ context: KeymapContext) -> Bool {
        guard event.type == .keyDown, context.editor?.hasMarkedText() != true else { return false }
        if event.keyCode == Key.escape.rawValue {
            let behavior = escapeBehavior(
                findHasFocus: FindController.shared.hasFocus,
                hasSuggestions: !EmojiSuggestions.shared.items.isEmpty,
                setting: context.escapeBehavior()
            )
            guard let behavior else { return false }
            if behavior == .losesFocus { context.onResignFocus() } else { context.onEscape() }
            return true
        }
        if let command = binding(for: event, context) {
            command()
            return true
        }
        let sections = rootActions(actionContext(context))
        let action = actionForEvent(sections, keyCode: event.keyCode, modifiers: event.shortcutModifiers)
        guard let action, !action.disabled else { return false }
        if let view = action.view {
            context.onOpenPanel(view)
        } else {
            runAction(action.id, context)
        }
        return true
    }

    /// keymap.ts Escape: nil when the find bar's fields (they close the bar) or the editor's emoji suggestions
    /// (it dismisses them) handle it; otherwise commands.ts `applyEscapeBehavior` with the setting.
    static func escapeBehavior(findHasFocus: Bool, hasSuggestions: Bool, setting: EscapeBehavior) -> EscapeBehavior? {
        findHasFocus || hasSuggestions ? nil : setting
    }

    /// commands.ts `actual-size`/`zoom-in`/`zoom-out`: the new zoom and its toast; nil for other ids.
    public static func zoom(for id: String, from zoom: Double) -> (zoom: Double, toast: String)? {
        let next: Double
        switch id {
        case "actual-size": return (Zoom.default, "Zoom reset to default")
        case "zoom-in": next = Zoom.next(zoom)
        case "zoom-out": next = Zoom.previous(zoom)
        default: return nil
        }
        return (next, "Zoomed to \(Int((next * 100).rounded()))%")
    }

    /// keymap.ts's fixed bindings in its order; a nil command falls through (no pinned note, no editor).
    private static func binding(for event: NSEvent, _ context: KeymapContext) -> (() -> Void)? {
        let run = { (id: String) in { runAction(id, context) } }
        let pinnedIds = context.store.pinnedShortcutNoteIds
        let pinned = Shortcut.pinned.firstIndex { $0.matches(event) }
            .flatMap { pinnedIds.indices.contains($0) ? pinnedIds[$0] : nil }
        let bindings: [([Shortcut], (() -> Void)?)] = [
            ([.goBack, .goBackAlternative], run("go-back")),
            ([.goForward, .goForwardAlternative], run("go-forward")),
            ([.toggleActionPanel], { context.onOpenPanel("root") }),
            ([.browse], { context.onOpenPanel("browse") }),
            ([.find], context.onFind),
            ([.new], run("new")),
            ([.delete], run("delete")),
            ([.toggleFormatBar], context.onToggleFormatBar),
            (Shortcut.pinned, pinned.map { id in { perform(context) { try await $0.setCurrentNote(id) } } }),
            ([.togglePin], run("toggle-pin"))
        ]
            + BlockFormat.allCases.map { ([$0.shortcut], run("format-\($0.rawValue)")) }
            + ListFormat.allCases.map { ([$0.shortcut], run("format-\($0.id)")) }
            + [([.link], context.editor?.isEditable == true ? context.onLink : nil)]
        return bindings.first { shortcuts, command in command != nil && shortcuts.contains { $0.matches(event) } }?.1
    }

    static func actionContext(_ context: KeymapContext) -> ActionContext {
        let store = context.store
        let editor = context.editor
        return ActionContext(
            note: store.currentNote.map { ($0.text, $0.pinned) },
            isPreviewingDeletedNote: store.previewingDeletedNote != nil,
            hasSelection: (editor?.selectedRange().length ?? 0) > 0,
            isInList: editor?.currentBlock.listFormat != nil,
            canNavigateBack: !store.navigateBackStack.isEmpty || store.previousNoteId != nil,
            canNavigateForward: !store.navigateForwardStack.isEmpty || store.nextNoteId != nil,
            isWindowAutoSizeEnabled: WindowAutoSize.isEnabled,
            zoom: editor?.zoom ?? Zoom.default
        )
    }

    /// Runs an action by id (commands.ts `runAction`); format ids need the editor to be first responder.
    public static func runAction(_ id: String, _ context: KeymapContext) {
        if let command = editorCommands[id] {
            if let editor = context.editor { command(editor) }
            return
        }
        if let command = storeCommands[id] { return perform(context, command) }
        if let command = Clipboard.commands[id] { return command(context) }
        switch id {
        case "find": context.onFind()
        case "format-link": context.onLink()
        case "toggle-format-bar": context.onToggleFormatBar()
        default: context.onAction(id)
        }
    }

    private static let editorCommands: [String: (NotesTextView) -> Void] = Dictionary(
        uniqueKeysWithValues: MarkFormat.allCases.map { mark in ("format-\(mark.rawValue)", { $0.toggleMark(mark) }) }
            + headingShortcuts.indices.map { index in ("heading\(index + 1)", { $0.toggleHeading(index + 1) }) }
            + [("format-codeBlock", { $0.toggleCodeBlock() }), ("format-blockquote", { $0.toggleBlockquote() })]
            + ListFormat.allCases.map { kind in ("format-\(kind.id)", { $0.toggleList(kind) }) }
            + [("move-list-item-up", { $0.moveListItemUp() }), ("move-list-item-down", { $0.moveListItemDown() })]
    )

    private static let storeCommands: [String: @MainActor (NoteStore) async throws -> Void] = [
        "new": { try await $0.createOrReuseEmptyNote() },
        "duplicate": { try await $0.duplicateNote() },
        "go-back": { try await $0.goBack() },
        "go-forward": { try await $0.goForward() },
        "delete": { store in
            if let id = store.currentNoteId { await store.deleteNote(id) }
        },
        "toggle-pin": { store in
            guard let note = store.currentNote else { return }
            if note.pinned == nil { store.pinNote(note.id) } else { store.unpinNote(note.id) }
        }
    ]

    private static func perform(
        _ context: KeymapContext, _ command: @escaping @MainActor (NoteStore) async throws -> Void
    ) {
        let store = context.store
        store.commitEditorEdit()
        Task {
            do {
                try await command(store)
            } catch {
                log.error("Keymap action failed: \(String(describing: error), privacy: .public)")
            }
        }
    }
}
