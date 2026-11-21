import Foundation
import Testing
@testable import NotesCore

struct NoteLinkTests {
    @Test func linkRoundTripsTheNoteId() throws {
        let link = NoteLink.url(for: "01ABC")
        #expect(link == "helm://notes/01ABC")
        #expect(NoteLink.noteId(in: try #require(URL(string: link))) == "01ABC")
    }

    @Test(arguments: ["https://notes/01ABC", "helm://quicklinks/01ABC", "helm://notes", "helm://notes/a/b"])
    func otherLinksAreNotNoteLinks(_ link: String) throws {
        #expect(NoteLink.noteId(in: try #require(URL(string: link))) == nil)
    }
}
