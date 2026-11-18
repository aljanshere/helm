import AppKit
import os
import NotesCore
import SwiftUI

private let log = Logger(subsystem: "com.aljan.helm", category: "notes")

extension NoteDate {
    /// Timestamps are written by `NoteDate.now()`.
    static func date(_ string: String) -> Date {
        guard let parsed = parse(string) else { preconditionFailure("not a NoteDate: \(string)") }
        return Date(timeIntervalSince1970: TimeInterval(parsed.seconds))
    }
}

/// BrowseNotesMenu.tsx: server-side search over live notes in "Pinned"/"Notes" sections, the current note selected;
/// the selected row's pin/delete act in place (⇧⌘P/⌃X), Enter opens it.
struct BrowseView: View {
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
        // Loaded before the first layout, so the panel opens at its full height.
        _notes = State(initialValue: Self.browse(store, filter: nil) ?? [])
        _selection = State(initialValue: store.currentNoteId)
    }

    static func sections(_ notes: [Note], currentNoteId: String?, now: Date = Date()) -> [MenuSection] {
        let row = { (note: Note) in
            MenuRow(
                id: note.id, title: Format.noteTitle(title: note.title, text: note.text),
                subtitle: subtitle(note, isCurrent: note.id == currentNoteId, now: now),
                subtitleDot: note.id == currentNoteId
            )
        }
        let pinned = notes.filter { $0.pinned != nil }
        return (pinned.isEmpty ? [] : [MenuSection(title: "Pinned", rows: pinned.map(row))])
            + [MenuSection(title: "Notes", rows: notes.filter { $0.pinned == nil }.map(row))]
    }

    static func subtitle(_ note: Note, isCurrent: Bool, now: Date = Date()) -> String {
        let characters = Format.pluralize(Format.countCharacters(note.text), "character")
        guard !isCurrent else { return "Current • \(characters)" }
        return "Opened \(Format.relativeTime(NoteDate.date(note.lastAccessedAt), now: now)) • \(characters)"
    }

    private static func browse(_ store: NoteStore, filter: String?) -> [Note]? {
        do {
            return try store.browseNotes(filter: filter)
        } catch {
            log.error("Could not browse notes: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    private var filter: String? {
        let filter = term.trimmingCharacters(in: .whitespacesAndNewlines)
        return filter.isEmpty ? nil : filter
    }

    /// The row MenuList shows selected: `selection`, or the first row once it is gone.
    private var selectedNote: Note? {
        let sections = Self.sections(notes, currentNoteId: store.currentNoteId)
        let id = MenuListModel(sections: sections, selectedID: selection).selectedID
        return notes.first { $0.id == id }
    }

    var body: some View {
        let selected = selectedNote
        MenuList(
            searchPlaceholder: "Search for notes…",
            sections: Self.sections(notes, currentNoteId: store.currentNoteId).map { section in
                var section = section
                section.rows = section.rows.map { row in
                    var row = row
                    if let selected, row.id == selected.id { row.accessory = .custom(AnyView(accessories(selected))) }
                    return row
                }
                return section
            },
            selection: $selection,
            onSearchChange: { term = $0 },
            onActivate: { open($0.id) },
            onEscape: { model.pop() },
            onHeightChange: onHeightChange
        )
        .task(id: filter) {
            try? await Task.sleep(for: .milliseconds(100))
            if !Task.isCancelled { reload() }
        }
        .onAppear { model.onViewKey = handleKey }
        .onDisappear { model.onViewKey = nil }
    }

    private func accessories(_ note: Note) -> some View {
        let pinned = note.pinned != nil
        return HStack(spacing: 2) {
            MenuIconButton(icon: pinned ? "pin.slash" : "pin", help: pinned ? "Unpin" : "Pin") { togglePin(note) }
            MenuIconButton(icon: "trash", help: "Delete note") { delete(note) }
        }
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        let isDelete = Shortcut.delete.matches(event)
        guard isDelete || Shortcut.togglePin.matches(event), let note = selectedNote else { return false }
        if isDelete { delete(note) } else { togglePin(note) }
        return true
    }

    private func reload() {
        if let notes = Self.browse(store, filter: filter) { self.notes = notes }
    }

    private func togglePin(_ note: Note) {
        if note.pinned == nil { store.pinNote(note.id) } else { store.unpinNote(note.id) }
        reload()
    }

    private func delete(_ note: Note) {
        Task {
            await store.deleteNote(note.id)
            reload()
        }
    }

    private func open(_ id: String) {
        model.onClose()
        Task {
            do {
                try await store.setCurrentNote(id)
            } catch {
                log.error("Could not open note: \(String(describing: error), privacy: .public)")
            }
        }
    }
}
