import ErrorReports
import Foundation
import Observation
import os

private let historyLimit = 100
private let log = Logger(subsystem: "com.aljan.helm", category: "notes")

public enum ToastVariant: Sendable {
    case success, failure, warning
}

private func pushHistory(_ stack: [String], _ id: String) -> [String] {
    stack.last == id ? stack : Array((stack + [id]).suffix(historyLimit))
}

/// Pops entries until one differs from `current`.
private func popHistory(_ stack: inout [String], skipping current: String) -> String? {
    while let id = stack.popLast() {
        if id != current { return id }
    }
    return nil
}

// ponytail: DB calls run synchronously on the main actor, so saves are single-flight and transitions cannot
// interleave; notes.ts's save queue, idle waiters and transition token would be dead code. Move the DB to a
// background queue if typing stutters, then port notes.ts `save()`/`whenIdle()` (lines 167–212) and `transition`.
/// The notes window's state over `NotesRepository`. Saves land before any reload,
/// so a fresh row never races an in-flight write. The editor calls `updateNote`/`updateCaret` on every change.
@MainActor @Observable
public final class NoteStore {
    public private(set) var currentNoteId: String?
    public private(set) var currentNote: Note?
    public private(set) var previousNoteId: String?
    public private(set) var nextNoteId: String?
    public private(set) var pinnedShortcutNoteIds: [String] = []
    public private(set) var navigateBackStack: [String] = []
    public private(set) var navigateForwardStack: [String] = []
    /// A Recently Deleted note shown read-only in place of the current note; switching notes clears it.
    public var previewingDeletedNote: Note?

    public var onToast: (_ title: ReportMessage, _ message: String?, _ variant: ToastVariant) -> Void = { _, _, _ in }
    /// A server row replaced local content (conflict dropped while the user had not typed); reload the editor.
    public var onReloadContent: (Note) -> Void = { _ in }

    private let repository: NotesRepository
    private let debounce: Duration
    private var knownUpdatedAt: [String: String] = [:]
    private var userTyped: Set<String> = []
    private var pendingEdit: (id: String, update: NoteUpdate)?
    private var pendingCaret: (id: String, position: Int)?
    private var editTask: Task<Void, Never>?
    private var caretTask: Task<Void, Never>?

    public init(repository: NotesRepository, debounce: Duration = .milliseconds(300)) {
        self.repository = repository
        self.debounce = debounce
    }

    public func loadWindowData(noteId: String?) throws {
        let data = try repository.windowData(noteId: noteId)
        if let note = data.currentNote, !userTyped.contains(note.id) { knownUpdatedAt[note.id] = note.updatedAt }
        currentNote = data.currentNote
        currentNoteId = data.currentNote?.id
        previousNoteId = data.previousNoteId
        nextNoteId = data.nextNoteId
        pinnedShortcutNoteIds = data.pinnedShortcutNoteIds
    }

    // MARK: - Save pipeline

    public func updateNote(_ id: String, text: String, title: String) {
        userTyped.insert(id)
        if let pending = pendingEdit, pending.id != id { logFailure { try commitEdit() } }
        pendingEdit = (id, NoteUpdate(title: title, text: text))
        editTask?.cancel()
        editTask = Task { [weak self, debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled, let self else { return }
            logFailure { try commitEdit() }
        }
    }

    /// Caret saves send no `expectedUpdatedAt` and never bump `updated_at`.
    public func updateCaret(_ id: String, position: Int) {
        if pendingCaret == nil, currentNote?.id == id, currentNote?.caretPosition == position { return }
        pendingCaret = (id, position)
        caretTask?.cancel()
        caretTask = Task { [weak self, debounce] in
            try? await Task.sleep(for: debounce)
            guard !Task.isCancelled, let self else { return }
            logFailure { try commitCaret() }
        }
    }

    public func hasPendingEdit() -> Bool {
        pendingEdit != nil
    }

    public func clearEditorUserTyped(_ id: String) {
        userTyped.remove(id)
    }

    public func flushForCriticalTransition() async -> Bool {
        if let caret = pendingCaret, pendingEdit?.id == caret.id {
            pendingEdit?.update.caretPosition = caret.position
            pendingCaret = nil
        }
        let edit = Result { try commitEdit() }
        let caret = Result { try commitCaret() }
        do {
            try edit.get()
            try caret.get()
            return true
        } catch {
            log.reportError("Failed to flush note changes before transition: \(error)")
            onToast(
                "Could not save note",
                "Your latest changes were not saved. Try again before closing or switching notes.",
                .failure
            )
            return false
        }
    }

    /// Debounced commits have no caller to report to (notes.ts leaves the rejection unhandled).
    private func logFailure(_ commit: () throws -> Void) {
        do { try commit() } catch { log.reportError("Failed to save note: \(error)") }
    }

    private func commitEdit() throws {
        editTask?.cancel()
        guard let edit = pendingEdit else { return }
        pendingEdit = nil
        try persist(edit.id, edit.update)
    }

    private func commitCaret() throws {
        caretTask?.cancel()
        guard let caret = pendingCaret else { return }
        pendingCaret = nil
        try persist(caret.id, NoteUpdate(caretPosition: caret.position))
    }

    private func persist(_ id: String, _ update: NoteUpdate) throws {
        let hasContent = update.title != nil || update.text != nil || update.rawContent != nil
        let saved: Note
        do {
            saved = try repository.update(
                id: id, update: update, expectedUpdatedAt: hasContent ? knownUpdatedAt[id] : nil
            )
        } catch NoteError.updateConflict {
            guard userTyped.contains(id) else {
                log.warning("Dropped a stale note update after a concurrent write")
                try loadWindowData(noteId: currentNoteId)
                if let note = currentNote, note.id == id { onReloadContent(note) }
                return
            }
            log.warning("Note update conflicted with a concurrent write; keeping the user's edit")
            saved = try repository.update(id: id, update: update, expectedUpdatedAt: nil)
        }
        knownUpdatedAt[id] = saved.updatedAt
        if hasContent { userTyped.remove(id) }
        if currentNote?.id == id { currentNote = saved }
    }

    // MARK: - Navigation

    public func setCurrentNote(_ id: String) async throws {
        previewingDeletedNote = nil
        guard currentNoteId != id else { return }
        // Loading an unknown id falls back to the newest note, so a dead link would silently open another note.
        guard let note = try repository.get(id: id), note.deletedAt == nil else { throw NoteError.noteNotFound }
        guard await flushForCriticalTransition() else { return }
        try open(id)
    }

    public func goBack() async throws {
        guard await flushForCriticalTransition(), let from = currentNoteId else { return }
        var back = navigateBackStack
        let popped = popHistory(&back, skipping: from)
        guard let target = popped ?? previousNoteId, target != from else { return }
        try switchTo(target)
        navigateBackStack = back
        if popped != nil { navigateForwardStack = pushHistory(navigateForwardStack, from) }
    }

    public func goForward() async throws {
        guard await flushForCriticalTransition(), let from = currentNoteId else { return }
        var forward = navigateForwardStack
        let popped = popHistory(&forward, skipping: from)
        guard let target = popped ?? nextNoteId, target != from else { return }
        try switchTo(target)
        navigateForwardStack = forward
        if popped != nil { navigateBackStack = pushHistory(navigateBackStack, from) }
    }

    @discardableResult
    public func createNote(text: String = "", rawContent: String? = nil) async throws -> Note? {
        guard await flushForCriticalTransition() else { return nil }
        let note = try repository.insert(text: text, rawContent: rawContent)
        try open(note.id)
        return note
    }

    public func createOrReuseEmptyNote() async throws {
        guard await flushForCriticalTransition() else { return }
        if let note = currentNote, note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            onToast("You already have an empty note", nil, .warning)
            return
        }
        try await createNote()
    }

    /// Duplicates the current note only.
    public func duplicateNote() async throws {
        guard await flushForCriticalTransition(), let note = currentNote,
              !note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              try await createNote(text: note.text, rawContent: note.rawContent) != nil
        else { return }
        onToast("Note duplicated", nil, .success)
    }

    /// Switches, then pushes the previous note onto the back stack and clears forward.
    private func open(_ id: String) throws {
        let from = currentNoteId
        try switchTo(id)
        if let from { navigateBackStack = pushHistory(navigateBackStack, from) }
        navigateForwardStack = []
    }

    private func switchTo(_ id: String) throws {
        try repository.touchAccessed(id: id)
        try loadWindowData(noteId: id)
        previewingDeletedNote = nil
    }

    // MARK: - Browse / Recently Deleted

    /// Every live note matching `filter`, 50 per page (BrowseNotesMenu's `browseAll`).
    public func browseNotes(filter: String?) throws -> [Note] {
        var notes: [Note] = []
        var cursor: String?
        repeat {
            let page = try repository.browse(cursor: cursor, limit: 50, filter: filter)
            notes += page.entries
            cursor = page.nextCursor
        } while cursor != nil
        return notes
    }

    public func listDeletedNotes() throws -> [Note] {
        try repository.listDeleted()
    }

    // MARK: - Mutations

    public func deleteNote(_ id: String) async {
        guard id == currentNoteId else {
            mutate(success: "Note deleted", failure: "Could not delete note") { try repository.delete(id: id) }
            return
        }
        do {
            try await deleteCurrentNote()
        } catch {
            onToast("Could not delete note", nil, .failure)
        }
    }

    /// Lands on next ?? previous ?? a new empty note.
    private func deleteCurrentNote() async throws {
        guard await flushForCriticalTransition(), let id = currentNoteId else { return }
        let neighbourId = nextNoteId ?? previousNoteId
        try repository.delete(id: id)
        navigateBackStack.removeAll { $0 == id }
        navigateForwardStack.removeAll { $0 == id }
        let target = try repository.windowData(noteId: neighbourId).currentNote ?? repository.insert(text: "")
        try switchTo(target.id)
        onToast("Note deleted", nil, .success)
    }

    public func pinNote(_ id: String) {
        mutate(success: "Pinned Note", failure: "Could not pin note") { try repository.pin(id: id) }
    }

    public func unpinNote(_ id: String) {
        mutate(success: "Unpinned Note", failure: "Could not unpin note") { try repository.unpin(id: id) }
    }

    public func recoverNote(_ id: String) {
        mutate(success: "Note Recovered", failure: "Could not recover note") { _ = try repository.recover(id: id) }
    }

    /// Restore from the deleted-note preview: recover, then open it.
    public func restoreNote(_ id: String) async throws {
        _ = try repository.recover(id: id)
        reloadWindowData()
        try await setCurrentNote(id)
        onToast("Note Restored", nil, .success)
    }

    public func permanentlyDeleteNote(_ id: String) throws {
        try repository.permanentlyDelete(id: id)
        reloadWindowData()
        onToast("Permanently deleted note", nil, .success)
    }

    public func emptyTrash() throws {
        try repository.emptyTrash()
    }

    /// Runs `action`, then reloads window data (notes.ts invalidates the notes query) and toasts.
    private func mutate(success: ReportMessage, failure: ReportMessage, _ action: () throws -> Void) {
        do {
            try action()
        } catch {
            onToast(failure, nil, .failure)
            return
        }
        reloadWindowData()
        onToast(success, nil, .success)
    }

    /// The mutation already landed, so a failed reload is logged rather than reported as a failed action.
    private func reloadWindowData() {
        do {
            try loadWindowData(noteId: currentNoteId)
        } catch {
            log.reportError("Failed to reload window data: \(error)")
        }
    }
}

extension NoteStore {
    /// Waits for the debounced saves scheduled so far, for tests.
    func drain() async {
        await editTask?.value
        await caretTask?.value
    }
}
