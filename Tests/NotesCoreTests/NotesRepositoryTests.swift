import Foundation
import GRDB
import Testing
@testable import NotesCore

/// Port of the 12 tests in the Tauri clone's `src-tauri/src/db.rs`.
struct NotesRepositoryTests {
    let repo: NotesRepository

    init() throws {
        repo = NotesRepository(db: try NotesCore.Database.inMemory())
    }

    private func set(_ sql: String, _ id: String) throws {
        try repo.db.write { conn in try conn.execute(sql: sql, arguments: [id]) }
    }

    private func insertIds(_ texts: [String]) throws -> [String] {
        try texts.map { try repo.insert(text: $0).id }
    }

    @Test func noteDateStepStrictlyIncreases() {
        #expect(NoteDate.step(after: "2999-01-01T00:00:00.000000000Z") == "2999-01-01T00:00:00.000000001Z")
        #expect(NoteDate.step(after: "2000-01-01T00:00:00.000000000Z") > "2000-01-01T00:00:00.000000000Z")
        #expect(NoteDate.now().count == "2000-01-01T00:00:00.000000000Z".count)
    }

    @Test func insertAndGet() throws {
        let raw = #"{"type":"doc"}"#
        let note = try repo.insert(text: "  Hello  \nworld", rawContent: raw)
        #expect(note.title == "Hello")
        #expect(note.rawContent == raw)
        #expect(note.createdAt == note.updatedAt)
        #expect(try repo.get(id: note.id) == note)
        #expect(try repo.insert(text: "  \nx").title == nil)
        #expect(try repo.insert(text: "x", title: "T").title == "T")
        #expect(try repo.get(id: "missing") == nil)
        #expect(try repo.count() == 3)
    }

    @Test func updateConflictAndCaret() throws {
        let note = try repo.insert(text: "a")
        let text = { (value: String) in NoteUpdate(title: value, text: value) }

        #expect(throws: NoteError.updateConflict) {
            try repo.update(id: note.id, update: text("b"), expectedUpdatedAt: "2000-01-01T00:00:00.000000000Z")
        }

        let updated = try repo.update(id: note.id, update: text("b"), expectedUpdatedAt: note.updatedAt)
        #expect(updated.text == "b" && updated.title == "b")
        #expect(updated.updatedAt > note.updatedAt)
        #expect(updated.rawContent == nil)

        let moved = try repo.update(id: note.id, update: NoteUpdate(caretPosition: 7), expectedUpdatedAt: nil)
        #expect(moved.caretPosition == 7)
        #expect(moved.updatedAt == updated.updatedAt)
        #expect(moved.text == "b")

        #expect(throws: NoteError.invalidNoteId) {
            try repo.update(id: "nope", update: text("c"), expectedUpdatedAt: nil)
        }
        try repo.delete(id: note.id)
        #expect(throws: NoteError.noteNotFound) {
            try repo.update(id: note.id, update: text("c"), expectedUpdatedAt: nil)
        }
    }

    @Test func deleteListDeletedRecover() throws {
        let first = try repo.insert(text: "a")
        let second = try repo.insert(text: "b")
        try repo.pin(id: first.id)
        let pinned = try #require(try repo.get(id: first.id))

        try repo.delete(id: first.id)
        let deleted = try #require(try repo.get(id: first.id))
        #expect(deleted.deletedAt != nil)
        #expect(deleted.pinned == nil)
        #expect(deleted.updatedAt > pinned.updatedAt)
        #expect(try repo.listDeleted().map(\.id) == [first.id])
        #expect(try repo.count() == 1)

        let recovered = try repo.recover(id: first.id)
        #expect(recovered.deletedAt == nil)
        #expect(recovered.updatedAt > deleted.updatedAt)
        #expect(try repo.listDeleted().isEmpty)
        #expect(throws: NoteError.noteNotFound) { try repo.recover(id: first.id) }

        try repo.deleteAll()
        #expect(try repo.count() == 0)
        #expect(try repo.listDeleted().count == 2)
        try repo.permanentlyDelete(id: second.id)
        #expect(try repo.listDeleted().map(\.id) == [first.id])
        try repo.emptyTrash()
        #expect(try repo.get(id: first.id) == nil)
    }

    @Test func purgeRespectsCutoff() throws {
        let old = try repo.insert(text: "old")
        let recent = try repo.insert(text: "recent")
        let live = try repo.insert(text: "live")
        try repo.delete(id: old.id)
        try repo.delete(id: recent.id)
        try set("UPDATE notes SET deleted_at = '2020-01-01T00:00:00.000000000Z' WHERE id = ?1", old.id)

        #expect(try repo.purgeOldDeleted(cutoff: "2021-01-01T00:00:00.000000000Z") == 1)
        #expect(try repo.get(id: old.id) == nil)
        #expect(try repo.listDeleted().map(\.id) == [recent.id])
        #expect(try repo.get(id: live.id) != nil)
    }

    @Test func windowDataPrevNext() throws {
        #expect(try repo.windowData(noteId: nil).currentNote == nil)
        let ids = try insertIds(["a", "b", "c"])
        for (id, second) in zip(ids, ["01", "02", "03"]) {
            try set("UPDATE notes SET updated_at = '2026-01-01T00:00:\(second).000000000Z' WHERE id = ?1", id)
        }

        let mid = try repo.windowData(noteId: ids[1])
        #expect(mid.currentNote?.id == ids[1])
        #expect(mid.previousNoteId == ids[2])
        #expect(mid.nextNoteId == ids[0])

        let newest = try repo.windowData(noteId: nil)
        #expect(newest.currentNote?.id == ids[2])
        #expect(newest.previousNoteId == nil)
        #expect(newest.nextNoteId == ids[1])

        let oldest = try repo.windowData(noteId: ids[0])
        #expect(oldest.previousNoteId == ids[1])
        #expect(oldest.nextNoteId == nil)

        try repo.delete(id: ids[0])
        let fallback = try repo.windowData(noteId: ids[0])
        #expect(fallback.currentNote != nil)
        #expect(fallback.currentNote?.id != ids[0])
    }

    @Test func browseOrdering() throws {
        let ids = try insertIds(["apple pie", "banana", "cherry", "notes about apple"])
        let (apple, banana, cherry, about) = (ids[0], ids[1], ids[2], ids[3])
        for (id, second) in zip(ids, ["01", "02", "03", "04"]) {
            try set("UPDATE notes SET last_accessed_at = '2026-01-01T00:00:\(second).000000000Z' WHERE id = ?1", id)
        }
        try repo.pin(id: cherry)
        try repo.pin(id: apple)

        let all = try repo.browse(cursor: nil, limit: 10, filter: nil)
        #expect(all.entries.map(\.id) == [cherry, apple, about, banana])
        #expect(all.nextCursor == nil)

        try set("UPDATE notes SET title = 'zzz', text = 'zzz apple' WHERE id = ?1", banana)
        let filtered = try repo.browse(cursor: nil, limit: 10, filter: "apple")
        #expect(filtered.entries.map(\.id) == [apple, about, banana])
        #expect(try repo.browse(cursor: nil, limit: 10, filter: "").entries.map(\.id) == all.entries.map(\.id))

        for filter in [nil, "apple"] {
            let full = try repo.browse(cursor: nil, limit: 10, filter: filter).entries
            var paged: [Note] = []
            var cursor: String?
            repeat {
                let page = try repo.browse(cursor: cursor, limit: 1, filter: filter)
                paged += page.entries
                cursor = page.nextCursor
            } while cursor != nil
            #expect(paged.map(\.id) == full.map(\.id))
        }
    }

    @Test func listFilterEscapesWildcards() throws {
        _ = try insertIds(["100% done", "100 done", "a_b", "ab", #"c\d"#])
        let texts = { (filter: String) in try repo.list(cursor: nil, limit: 10, filter: filter).entries.map(\.text) }
        #expect(try texts("100%") == ["100% done"])
        #expect(try texts("a_b") == ["a_b"])
        #expect(try texts(#"\"#) == [#"c\d"#])
        #expect(try texts("DONE").count == 2)
    }

    @Test func pinUnpinMove() throws {
        let ids = try insertIds(["a", "b", "c"])
        let (first, second, third) = (ids[0], ids[1], ids[2])
        let shortcuts = { try repo.windowData(noteId: nil).pinnedShortcutNoteIds }
        let before = try #require(try repo.get(id: first))
        for id in ids {
            try repo.pin(id: id)
        }
        let after = try #require(try repo.get(id: first))
        #expect(after.updatedAt > before.updatedAt)
        #expect(after.pinned == 1000)
        #expect(try shortcuts() == [first, second, third])

        try repo.pin(id: first)
        #expect(try shortcuts() == [first, second, third])
        try repo.movePinnedUp(id: third)
        #expect(try shortcuts() == [first, third, second])
        try repo.movePinnedUp(id: first)
        #expect(try shortcuts() == [first, third, second])
        try repo.movePinnedDown(id: first)
        #expect(try shortcuts() == [third, first, second])
        try repo.movePinnedDown(id: second)
        #expect(try shortcuts() == [third, first, second])
        try repo.unpin(id: third)
        #expect(try shortcuts() == [first, second])
        #expect(try repo.get(id: third)?.pinned == nil)
        try repo.movePinnedUp(id: third)
        #expect(try shortcuts() == [first, second])
    }

    @Test func pinnedShortcutsLimitedToNine() throws {
        let pinned = try insertIds((0..<11).map(String.init))
        for id in pinned {
            try repo.pin(id: id)
        }
        #expect(try repo.windowData(noteId: nil).pinnedShortcutNoteIds == Array(pinned[..<9]))
    }

    @Test func listPaginationHasNoGapsOrDuplicates() throws {
        let notes = try insertIds((0..<7).map { "n\($0)" })
        try repo.db.write { conn in
            try conn.execute(sql: "UPDATE notes SET updated_at = '2026-01-01T00:00:00.000000000Z'")
        }
        try set("UPDATE notes SET updated_at = '2026-01-02T00:00:00.000000000Z' WHERE id = ?1", notes[3])
        try repo.pin(id: notes[5])
        try repo.pin(id: notes[1])

        let full = try repo.list(cursor: nil, limit: 100, filter: nil)
        #expect(full.nextCursor == nil)
        #expect(full.entries.count == 7)
        #expect(full.entries.prefix(3).map(\.id) == [notes[5], notes[1], notes[3]])

        var paged: [Note] = []
        var cursor: String?
        repeat {
            let page = try repo.list(cursor: cursor, limit: 2, filter: nil)
            #expect(page.entries.count <= 2)
            paged += page.entries
            cursor = page.nextCursor
        } while cursor != nil
        #expect(paged.map(\.id) == full.entries.map(\.id))
    }

    /// Not in db.rs: on-disk open creates the parent dir, enables WAL + foreign keys, migrates.
    /// Leaves its files in $TMPDIR.
    @Test func openCreatesParentDirectoryInWALMode() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "notes-app-\(UUID())/sub/notes.sqlite")
        let queue = try NotesCore.Database.open(at: url)
        let (journalMode, foreignKeys) = try queue.read { conn in
            (try String.fetchOne(conn, sql: "PRAGMA journal_mode"), try Int.fetchOne(conn, sql: "PRAGMA foreign_keys"))
        }
        #expect(journalMode == "wal")
        #expect(foreignKeys == 1)
        #expect(try NotesRepository(db: queue).count() == 0)
    }

    @Test func settingsUpsert() throws {
        #expect(try repo.settingsGet(key: "hotkey") == nil)
        try repo.settingsSet(key: "hotkey", value: "Alt+N")
        try repo.settingsSet(key: "hotkey", value: "Alt+M")
        #expect(try repo.settingsGet(key: "hotkey") == "Alt+M")
    }
}
