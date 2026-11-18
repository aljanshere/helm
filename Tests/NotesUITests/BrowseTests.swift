import Foundation
import NotesCore
import Testing
@testable import NotesUI

@MainActor
struct BrowseTests {
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// `Note` has no public memberwise init; it is Codable.
    private static func note(
        _ id: String, _ text: String, pinned: Double? = nil, accessed: TimeInterval = 0, deleted: TimeInterval? = nil
    ) throws -> Note {
        let stamp = { (ago: TimeInterval) in NoteDate.format(seconds: Int(now.timeIntervalSince1970 - ago), nanos: 0) }
        let fields: [String: Any?] = [
            "id": id, "text": text, "pinned": pinned, "createdAt": stamp(0), "updatedAt": stamp(0),
            "deletedAt": deleted.map(stamp), "lastAccessedAt": stamp(accessed), "caretPosition": 0
        ]
        let json = try JSONSerialization.data(withJSONObject: fields.compactMapValues { $0 })
        return try JSONDecoder().decode(Note.self, from: json)
    }

    private let notes: [Note]

    init() throws {
        notes = [
            try Self.note("a", "Alpha\nbody", accessed: 120),
            try Self.note("p", "Pinned one", pinned: 1000, accessed: 3600),
            try Self.note("c", " x ", accessed: 30)
        ]
    }

    @Test func subtitlesForCurrentAndOpenedNotes() {
        #expect(BrowseView.subtitle(notes[0], isCurrent: true, now: Self.now) == "Current • 10 characters")
        #expect(
            BrowseView.subtitle(notes[0], isCurrent: false, now: Self.now) == "Opened 2 minutes ago • 10 characters"
        )
        #expect(BrowseView.subtitle(notes[2], isCurrent: false, now: Self.now) == "Opened just now • 1 character")
    }

    @Test func pinnedSectionComesFirstAndOnlyWhenPinnedNotesExist() {
        let sections = BrowseView.sections(notes, currentNoteId: "a", now: Self.now)
        #expect(sections.map(\.title) == ["Pinned", "Notes"])
        #expect(sections.map { $0.rows.map(\.id) } == [["p"], ["a", "c"]])
        #expect(sections[1].rows[0].title == "Alpha")
        #expect(sections[1].rows.map(\.subtitleDot) == [true, false])

        let unpinned = BrowseView.sections([notes[0], notes[2]], currentNoteId: nil, now: Self.now)
        #expect(unpinned.map(\.title) == ["Notes"])
    }

    @Test func currentNoteIsSelectedByDefault() {
        let sections = BrowseView.sections(notes, currentNoteId: "c", now: Self.now)
        let model = MenuListModel(sections: sections, selectedID: "c")
        #expect(model.rows.firstIndex { $0.id == model.selectedID } == 2)
        #expect(MenuListModel(sections: sections, selectedID: "gone").selectedID == "p")
    }

    @Test func recentlyDeletedFiltersByTitleAndHidesTheBannerWhileSearching() throws {
        let deleted = [
            try Self.note("a", "Groceries", deleted: 2 * 86_400),
            try Self.note("b", "Ideas\ngroceries in body", deleted: 60)
        ]
        let rows = RecentlyDeletedView.rows(deleted, term: "", now: Self.now)
        #expect(rows.map(\.id) == ["a", "b"])
        #expect(rows.map(\.subtitle) == ["Deleted 2 days ago • 9 characters", "Deleted 1 minute ago • 23 characters"])
        #expect(RecentlyDeletedView.rows(deleted, term: " GROC ", now: Self.now).map(\.id) == ["a"])
        #expect(RecentlyDeletedView.banner(term: "")
            == "Notes in Recently Deleted will be permanently removed after 60 days.")
        #expect(RecentlyDeletedView.banner(term: "g") == nil)
    }
}
