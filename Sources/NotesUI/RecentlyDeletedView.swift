import AppKit
import ErrorReports
import os
import NotesCore
import SwiftUI

private let log = Logger(subsystem: "com.aljan.helm", category: "notes")

/// commands.ts `alert` as a sheet: `button` is the default (right-most) button, next to Cancel.
@MainActor
func confirmationAlert(_ title: String, _ message: String, button: String) -> NSAlert {
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.addButton(withTitle: button)
    alert.addButton(withTitle: "Cancel")
    return alert
}

/// RecentlyDeletedMenu.tsx: deleted notes filtered by title; Enter previews one read-only in the notes window, the
/// selected row restores or (after a confirmation there) permanently deletes.
struct RecentlyDeletedView: View {
    let store: NoteStore
    let model: ActionPanelModel
    let onHeightChange: (CGFloat) -> Void

    @State private var notes: [Note]
    @State private var term = ""
    @State private var selection: String?

    init(store: NoteStore, model: ActionPanelModel, onHeightChange: @escaping (CGFloat) -> Void) {
        self.store = store
        self.model = model
        self.onHeightChange = onHeightChange
        _notes = State(initialValue: Self.listDeleted(store) ?? [])
    }

    /// Hidden while searching.
    static func banner(term: String) -> String? {
        term.isEmpty ? "Notes in Recently Deleted will be permanently removed after 60 days." : nil
    }

    static func rows(_ notes: [Note], term: String, now: Date = Date()) -> [MenuRow] {
        let query = term.trimmingCharacters(in: .whitespacesAndNewlines)
        return notes.compactMap { note in
            let title = Format.noteTitle(title: note.title, text: note.text)
            guard query.isEmpty || title.localizedCaseInsensitiveContains(query), let deletedAt = note.deletedAt
            else { return nil }
            let characters = Format.pluralize(Format.countCharacters(note.text), "character")
            return MenuRow(
                id: note.id, title: title,
                subtitle: "Deleted \(Format.relativeTime(NoteDate.date(deletedAt), now: now)) • \(characters)"
            )
        }
    }

    private static func listDeleted(_ store: NoteStore) -> [Note]? {
        do {
            return try store.listDeletedNotes()
        } catch {
            log.reportError("Could not list deleted notes: \(error, privacy: .public)")
            return nil
        }
    }

    var body: some View {
        let rows = Self.rows(notes, term: term)
        let selectedID = MenuListModel(sections: [MenuSection(rows: rows)], selectedID: selection).selectedID
        MenuList(
            searchPlaceholder: "Search for deleted notes…",
            sections: [MenuSection(rows: rows.map { row in
                var row = row
                if row.id == selectedID, let note = notes.first(where: { $0.id == row.id }) {
                    row.accessory = .custom(AnyView(accessories(note)))
                }
                return row
            })],
            selection: $selection,
            onSearchChange: { term = $0 },
            header: Self.banner(term: term).map { AnyView(banner($0)) },
            onActivate: { row in
                if let note = notes.first(where: { $0.id == row.id }) { preview(note) }
            },
            onEscape: { model.pop() },
            onHeightChange: onHeightChange
        )
    }

    private func banner(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(.yellow.opacity(0.85))
            .multilineTextAlignment(.center)
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(.yellow.opacity(0.1), in: .rect(cornerRadius: 8))
            .padding(.bottom, 8)
    }

    private func accessories(_ note: Note) -> some View {
        HStack(spacing: 2) {
            MenuIconButton(icon: "arrow.counterclockwise", help: "Restore note") {
                store.recoverNote(note.id)
                if let notes = Self.listDeleted(store) { self.notes = notes }
            }
            MenuIconButton(icon: "trash", help: "Permanently delete") { confirmPermanentDelete(note) }
        }
    }

    private func preview(_ note: Note) {
        model.onClose()
        // The live editor leaves the window while the preview shows; its last keystrokes go to the store first.
        store.commitEditorEdit()
        store.previewingDeletedNote = note
    }

    private func confirmPermanentDelete(_ note: Note) {
        guard let window = model.notesWindow else { return }
        model.onClose()
        let alert = confirmationAlert(
            "Permanently Delete Note?", "This note will be permanently deleted. This action cannot be undone.",
            button: "Delete"
        )
        alert.buttons[0].hasDestructiveAction = true
        Task {
            guard await alert.beginSheetModal(for: window) == .alertFirstButtonReturn else { return }
            do {
                try store.permanentlyDeleteNote(note.id)
                NotesEditor.Coordinator.saveFolds([], of: note.id)
            } catch {
                log.reportError("Could not permanently delete note: \(error, privacy: .public)")
            }
        }
    }
}
