import Foundation
import GRDB
import Testing
@testable import HelmCore

@MainActor
struct SnippetsRepositoryTests {
    private let database: DatabaseQueue

    init() throws {
        database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
    }

    @Test(arguments: SnippetLanguage.allCases)
    func languageSurvivesAWriteAndARead(_ language: SnippetLanguage) throws {
        let saved = try SnippetsRepository(database).insert(
            name: "Sample", text: #"{"name": "{clipboard}"}"#, keyword: ";s", language: language
        )
        #expect(try SnippetsRepository(database).all == [saved])
        #expect(saved.language == language)
    }

    @Test func updateChangesTheRowInPlace() throws {
        let repository = try SnippetsRepository(database)
        var snippet = try repository.insert(name: "Sig", text: "Best, Aljan", keyword: ";sig", language: .plain)
        snippet.text = "print('hi')"
        snippet.keyword = ";py"
        snippet.language = .python
        try repository.update(snippet)
        #expect(try SnippetsRepository(database).all == [snippet])
    }

    @Test func rejectsAKeywordAnotherSnippetHolds() throws {
        let repository = try SnippetsRepository(database)
        try repository.insert(name: "Sig", text: "Best, Aljan", keyword: ";sig", language: .plain)
        #expect(throws: SnippetError.keywordTaken(owner: "Sig")) {
            try repository.insert(name: "Other", text: "x", keyword: ";sig", language: .plain)
        }
        var other = try repository.insert(name: "Other", text: "x", keyword: nil, language: .plain)
        other.keyword = ";sig"
        #expect(throws: SnippetError.keywordTaken(owner: "Sig")) { try repository.update(other) }
        #expect(try SnippetsRepository(database).all.compactMap(\.keyword) == [";sig"])
    }

    @Test func keepsItsOwnKeywordOnUpdate() throws {
        let repository = try SnippetsRepository(database)
        var snippet = try repository.insert(name: "Sig", text: "Best, Aljan", keyword: ";sig", language: .plain)
        snippet.name = "Signature"
        try repository.update(snippet)
        #expect(try SnippetsRepository(database).all == [snippet])
    }

    @Test func letsManySnippetsHaveNoKeyword() throws {
        let repository = try SnippetsRepository(database)
        try repository.insert(name: "A", text: "a", keyword: nil, language: .plain)
        try repository.insert(name: "B", text: "b", keyword: nil, language: .plain)
        #expect(try SnippetsRepository(database).all.count == 2)
    }

    @Test func acceptsTextUpTo65536CharactersAndRejectsLonger() throws {
        let repository = try SnippetsRepository(database)
        let longest = String(repeating: "é", count: 65_536)
        try repository.insert(name: "Long", text: longest, keyword: nil, language: .plain)
        #expect(throws: SnippetError.textTooLong) {
            try repository.insert(name: "Too long", text: longest + "x", keyword: nil, language: .plain)
        }
        #expect(try SnippetsRepository(database).all.map(\.name) == ["Long"])
    }

    @Test(arguments: ["my sig", "tab\tsig", "line\nsig", "\"sig", "'sig", "`sig", "“sig”", ""])
    func rejectsAnInvalidKeyword(_ keyword: String) throws {
        let repository = try SnippetsRepository(database)
        #expect(throws: SnippetError.invalidKeyword) {
            try repository.insert(name: "Sig", text: "x", keyword: keyword, language: .plain)
        }
        #expect(repository.all.isEmpty)
    }

    @Test(arguments: [";sig", "sig!", "@@mail", "ıəğ", "->", String(repeating: "é", count: 64)])
    func acceptsAValidKeyword(_ keyword: String) {
        #expect(SnippetsRepository.isValidKeyword(keyword))
    }

    /// The typed-keyword buffer holds 64 characters, so a 65-character keyword could never expand.
    @Test func rejectsAKeywordLongerThanTheBuffer() {
        #expect(!SnippetsRepository.isValidKeyword(String(repeating: "a", count: 65)))
    }

    @Test func idsAreULIDsThatSortInCreationOrder() throws {
        let repository = try SnippetsRepository(database)
        let first = try repository.insert(
            name: "A", text: "a", keyword: nil, language: .plain, at: Date(timeIntervalSince1970: 1_000)
        )
        let second = try repository.insert(
            name: "B", text: "b", keyword: nil, language: .plain, at: Date(timeIntervalSince1970: 2_000)
        )
        #expect(first.id.count == 26)
        #expect(first.id.allSatisfy { "0123456789ABCDEFGHJKMNPQRSTVWXYZ".contains($0) })
        #expect(first.id < second.id)
    }

    @Test func duplicateCopiesEverythingButTheKeyword() throws {
        let repository = try SnippetsRepository(database)
        let original = try repository.insert(name: "Sig", text: "{}", keyword: ";sig", language: .json)
        let copy = try #require(try repository.duplicate(original.id))
        #expect(copy.id != original.id)
        #expect(copy.name == "Sig Copy")
        #expect(copy.text == original.text)
        #expect(copy.keyword == nil)
        #expect(copy.language == .json)
    }

    @Test func deleteFreesTheKeyword() throws {
        let repository = try SnippetsRepository(database)
        let gone = try repository.insert(name: "Sig", text: "x", keyword: ";sig", language: .plain)
        try repository.delete(gone.id)
        let next = try repository.insert(name: "New", text: "y", keyword: ";sig", language: .plain)
        #expect(try SnippetsRepository(database).all == [next])
    }

    @Test func tableRejectsALanguageOutsideTheCheck() throws {
        #expect(throws: DatabaseError.self) {
            try database.write { db in
                try db.execute(
                    sql: """
                        INSERT INTO snippets (id, name, text, language, created_at, updated_at)
                        VALUES ('1', 'x', 'x', 'ruby', '', '')
                        """
                )
            }
        }
    }
}
