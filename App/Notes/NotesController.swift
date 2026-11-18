import AppKit
import os
import NotesCore
import NotesUI

private let log = Logger(subsystem: "com.aljan.helm", category: "notes")

/// Owns `notes.sqlite` in Helm's data folder and the notes window, which is built on first use.
@MainActor
final class NotesController {
    private let store: NoteStore
    private let settings: NotesCore.Settings
    private lazy var panel = NotesPanel(store: store, settings: settings)

    init(dataDirectory: URL) throws {
        let url = NotesCore.Database.defaultURL(in: dataDirectory)
        let repository = NotesRepository(db: try NotesCore.Database.open(at: url))
        store = NoteStore(repository: repository)
        try store.loadWindowData(noteId: nil)
        if store.currentNote == nil {
            _ = try repository.insert(text: "")
            try store.loadWindowData(noteId: nil)
        }
        store.onToast = { ToastCenter.shared.show(title: $0, message: $1, variant: $2) }
        settings = try Settings(repository: repository)
        Self.purgeOldDeleted(repository)
        _ = Timer.scheduledTimer(withTimeInterval: 24 * 60 * 60, repeats: true) { _ in
            Self.purgeOldDeleted(repository)
        }
    }

    func run(_ command: NotesCommand) {
        log.notice("notes.command \(String(describing: command), privacy: .public)")
        switch command {
        case .toggle: panel.toggle()
        case .create: panel.createNote()
        case .search: panel.searchNotes()
        }
    }

    /// `applicationWillTerminate` returns before a flush `Task` could run, so termination waits for it.
    func terminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        store.commitEditorEdit()
        // A failed flush already toasted; quitting would drop the unsaved edit.
        Task { [store] in sender.reply(toApplicationShouldTerminate: await store.flushForCriticalTransition()) }
        return .terminateLater
    }

    /// Recently Deleted keeps notes for 60 days.
    private nonisolated static func purgeOldDeleted(_ repository: NotesRepository) {
        let cutoff = NoteDate.format(seconds: Int(Date().timeIntervalSince1970) - 60 * 24 * 60 * 60, nanos: 0)
        do {
            _ = try repository.purgeOldDeleted(cutoff: cutoff)
        } catch {
            log.error("purge of old deleted notes failed: \(String(describing: error), privacy: .public)")
        }
    }
}
