import Foundation
import GRDB
import Testing
@testable import NotesCore

/// Saves, navigation, history and delete.
@MainActor
final class NoteStoreTests {
    let repo: NotesRepository
    let store: NoteStore
    var toasts: [String] = []
    var reloaded: [Note] = []

    init() throws {
        repo = NotesRepository(db: try NotesCore.Database.inMemory())
        store = NoteStore(repository: repo, debounce: .milliseconds(10))
        store.onToast = { [unowned self] title, message, variant in
            toasts.append("\(variant) \(title.shown)" + (message.map { ": \($0)" } ?? ""))
        }
        store.onReloadContent = { [unowned self] note in reloaded.append(note) }
        // `NotesRepository.update` always SETs text, so this logs every save as "text@caret".
        try exec("""
            CREATE TABLE saves (entry TEXT NOT NULL);
            CREATE TRIGGER record_save AFTER UPDATE OF text ON notes
            BEGIN INSERT INTO saves VALUES (NEW.text || '@' || NEW.caret_position); END
            """)
    }

    private func exec(_ sql: String) throws {
        try repo.db.write { conn in try conn.execute(sql: sql) }
    }

    private func saves() throws -> [String] {
        try repo.db.read { conn in try String.fetchAll(conn, sql: "SELECT entry FROM saves ORDER BY rowid") }
    }

    private func failSaves(of id: String) throws {
        try exec("""
            CREATE TRIGGER fail_saves BEFORE UPDATE OF text ON notes WHEN NEW.id = '\(id)'
            BEGIN SELECT RAISE(ABORT, 'disk full'); END
            """)
    }

    /// Lets the 10 ms debounce fire.
    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(100))
    }

    private func open(_ text: String) throws -> String {
        let id = try repo.insert(text: text).id
        try store.loadWindowData(noteId: id)
        return id
    }

    /// Fixed `updated_at`, oldest first, so neighbours (`updated_at DESC`) are deterministic.
    private func insert(_ texts: String...) throws -> [String] {
        try texts.enumerated().map { index, text in
            let id = try repo.insert(text: text).id
            try exec("UPDATE notes SET updated_at = '2000-01-01T00:00:0\(index).000000000Z' WHERE id = '\(id)'")
            return id
        }
    }

    private func overwrite(_ id: String, with text: String) throws {
        _ = try repo.update(id: id, update: NoteUpdate(title: text, text: text), expectedUpdatedAt: nil)
    }

    @Test func coalescesEditsAndDebouncesCaretSeparately() async throws {
        let id = try open("a")
        store.updateNote(id, text: "b", title: "b")
        store.updateNote(id, text: "bc", title: "bc")
        store.updateNote(id, text: "bcd", title: "bcd")
        #expect(store.hasPendingEdit())
        try await settle()
        #expect(try saves() == ["bcd@0"])
        #expect(store.currentNote?.text == "bcd")
        #expect(!store.hasPendingEdit())

        let updatedAt = try repo.get(id: id)?.updatedAt
        store.updateCaret(id, position: 2)
        store.updateCaret(id, position: 3)
        try await settle()
        #expect(try saves() == ["bcd@0", "bcd@3"])
        #expect(try repo.get(id: id)?.updatedAt == updatedAt)

        store.updateNote(id, text: "x", title: "x")
        store.updateCaret(id, position: 1)
        #expect(await store.flushForCriticalTransition())
        #expect(try saves() == ["bcd@0", "bcd@3", "x@1"])
    }

    @Test func conflictAfterTypingRetriesWithoutExpectedUpdatedAt() async throws {
        let id = try open("a")
        store.updateNote(id, text: "b", title: "b")
        try overwrite(id, with: "server")
        try await settle()
        #expect(try saves() == ["server@0", "b@0"])
        #expect(store.currentNote?.text == "b")
        #expect(reloaded.isEmpty)
    }

    @Test func conflictWithoutTypingDropsTheEditAndReloads() async throws {
        let id = try open("a")
        store.updateNote(id, text: "b", title: "b")
        store.clearEditorUserTyped(id)
        try overwrite(id, with: "server")
        try await settle()
        #expect(try saves() == ["server@0"])
        #expect(store.currentNote?.text == "server")
        #expect(reloaded.map(\.text) == ["server"])

        store.updateNote(id, text: "c", title: "c")
        store.clearEditorUserTyped(id)
        try await settle()
        #expect(try saves() == ["server@0", "c@0"])
    }

    @Test func failedFlushToastsStillSavesOtherNotesAndBlocksNavigation() async throws {
        let id = try open("a")
        let other = try repo.insert(text: "other").id
        try failSaves(of: id)
        store.updateNote(id, text: "b", title: "b")
        store.updateCaret(other, position: 3)
        #expect(await store.flushForCriticalTransition() == false)
        #expect(try saves() == ["other@3"])
        #expect(toasts == [
            "failure Could not save note: Your latest changes were not saved. "
                + "Try again before closing or switching notes."
        ])

        store.updateNote(id, text: "c", title: "c")
        try await store.setCurrentNote(other)
        #expect(store.currentNoteId == id)
        #expect(toasts.count == 2)
    }

    @Test func backAndForwardFallBackToNeighbours() async throws {
        let ids = try insert("a", "b", "c")
        let (oldest, middle, newest) = (ids[0], ids[1], ids[2])
        try store.loadWindowData(noteId: middle)
        #expect(store.previousNoteId == newest && store.nextNoteId == oldest)

        try await store.goBack()
        #expect(store.currentNoteId == newest && store.navigateForwardStack.isEmpty)
        try await store.goForward()
        #expect(store.currentNoteId == middle && store.navigateBackStack.isEmpty)

        try await store.setCurrentNote(oldest)
        try await store.setCurrentNote(newest)
        #expect(store.navigateBackStack == [middle, oldest])
        try await store.goBack()
        #expect(store.currentNoteId == oldest && store.navigateForwardStack == [newest])
        try await store.goBack()
        #expect(store.currentNoteId == middle && store.navigateForwardStack == [newest, oldest])
        try await store.goForward()
        #expect(store.currentNoteId == oldest && store.navigateBackStack == [middle])
        try await store.goForward()
        #expect(store.currentNoteId == newest && store.navigateBackStack == [middle, oldest])
        #expect(store.navigateForwardStack.isEmpty)
    }

    @Test func failedSwitchLeavesHistoryUntouched() async throws {
        let ids = try insert("a", "b", "c")
        let (oldest, middle, newest) = (ids[0], ids[1], ids[2])
        try store.loadWindowData(noteId: middle)
        try await store.setCurrentNote(oldest)
        try await store.setCurrentNote(newest)
        try await store.goBack()
        #expect(store.navigateBackStack == [middle] && store.navigateForwardStack == [newest])
        try exec("""
            CREATE TRIGGER fail_switches BEFORE UPDATE OF last_accessed_at ON notes
            BEGIN SELECT RAISE(ABORT, 'disk full'); END
            """)

        await #expect(throws: (any Error).self) { try await self.store.goBack() }
        await #expect(throws: (any Error).self) { try await self.store.goForward() }
        await #expect(throws: (any Error).self) { try await self.store.setCurrentNote(middle) }
        #expect(store.currentNoteId == oldest)
        #expect(store.navigateBackStack == [middle] && store.navigateForwardStack == [newest])
    }

    @Test func switchingToAMissingOrDeletedNoteThrowsAndStaysPut() async throws {
        let ids = try insert("a", "b")
        try store.loadWindowData(noteId: ids[0])
        try repo.delete(id: ids[1])

        await #expect(throws: NoteError.self) { try await self.store.setCurrentNote(ids[1]) }
        await #expect(throws: NoteError.self) { try await self.store.setCurrentNote("01M7X68XD0RQ70T40HPP0G0Q42") }
        #expect(store.currentNoteId == ids[0])
    }

    @Test func duplicateCopiesRawContent() async throws {
        let id = try repo.insert(text: "a", rawContent: "<p>a</p>").id
        try store.loadWindowData(noteId: id)
        try await store.duplicateNote()
        #expect(store.currentNoteId != id)
        #expect(store.currentNote?.rawContent == "<p>a</p>")
        #expect(toasts == ["success Note duplicated"])
    }

    @Test func historyIsCappedAt100() async throws {
        let ids = try insert("a", "b")
        try store.loadWindowData(noteId: ids[0])
        for index in 1...150 {
            try await store.setCurrentNote(ids[index % 2])
        }
        #expect(store.navigateBackStack.count == 100)
        #expect(store.navigateBackStack.last == ids[1])
    }

    @Test func deletingCurrentLandsOnNextThenPreviousThenNewNote() async throws {
        let ids = try insert("a", "b", "c")
        try store.loadWindowData(noteId: ids[1])
        await store.deleteNote(ids[1])
        #expect(store.currentNoteId == ids[0])
        await store.deleteNote(ids[0])
        #expect(store.currentNoteId == ids[2])
        await store.deleteNote(ids[2])
        #expect(store.currentNote?.text == "")
        #expect(try repo.count() == 1)
        #expect(toasts == Array(repeating: "success Note deleted", count: 3))
    }

    @Test func browsePagesThroughEveryMatch() throws {
        for index in 0..<120 {
            _ = try repo.insert(text: index % 2 == 0 ? "even \(index)" : "odd \(index)")
        }
        #expect(try store.browseNotes(filter: nil).count == 120)
        #expect(try store.browseNotes(filter: "even").count == 60)
    }

    @Test func restoringOrSwitchingEndsTheDeletedPreview() async throws {
        let ids = try insert("a", "b", "c")
        try store.loadWindowData(noteId: ids[0])
        try repo.delete(id: ids[1])
        let deleted = try #require(try store.listDeletedNotes().first)
        #expect(deleted.id == ids[1])

        store.previewingDeletedNote = deleted
        try await store.setCurrentNote(ids[0])
        #expect(store.previewingDeletedNote == nil)

        store.previewingDeletedNote = deleted
        try await store.goBack()
        #expect(store.currentNoteId != ids[0] && store.previewingDeletedNote == nil)

        store.previewingDeletedNote = deleted
        try await store.restoreNote(ids[1])
        #expect(store.currentNoteId == ids[1] && store.previewingDeletedNote == nil)
        #expect(toasts == ["success Note Restored"])
    }
}
