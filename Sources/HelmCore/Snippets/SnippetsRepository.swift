import Foundation
import GRDB

extension SnippetLanguage: DatabaseValueConvertible {}

public enum SnippetError: Error, Equatable {
    case textTooLong
    case invalidKeyword
    case keywordTaken(owner: String)
}

/// The `snippets` table, read once at launch and written through on every change.
@MainActor
public final class SnippetsRepository {
    public static let maxTextLength = 65_536

    private let writer: any DatabaseWriter
    public private(set) var all: [Snippet]

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        let rows = try writer.read { db in try Row.fetchAll(db, sql: "SELECT * FROM snippets ORDER BY created_at") }
        all = rows.map { row in
            Snippet(
                id: row["id"], name: row["name"], text: row["text"], keyword: row["keyword"], language: row["language"]
            )
        }
    }

    nonisolated static func createTable(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE snippets (
                id TEXT NOT NULL PRIMARY KEY,
                name TEXT NOT NULL,
                text TEXT NOT NULL,
                keyword TEXT UNIQUE,
                language TEXT NOT NULL DEFAULT 'plain' CHECK (language IN
                    ('plain', 'json', 'shell', 'swift', 'javascript', 'typescript', 'python', 'sql', 'html')),
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            ) STRICT, WITHOUT ROWID
            """)
    }

    /// A keyword has 1 to 64 characters and no whitespace, quotes, or backticks. The typed-keyword buffer holds 64
    /// characters, so a longer keyword could never expand.
    public static func isValidKeyword(_ keyword: String) -> Bool {
        (1...KeywordBuffer.capacity).contains(keyword.count)
            && !keyword.contains { $0.isWhitespace || "\"'`“”‘’".contains($0) }
    }

    public subscript(id: String) -> Snippet? {
        all.first { $0.id == id }
    }

    @discardableResult
    public func insert(
        name: String, text: String, keyword: String?, language: SnippetLanguage, at now: Date = Date()
    ) throws -> Snippet {
        let snippet = Snippet(id: ulid(at: now), name: name, text: text, keyword: keyword, language: language)
        try validate(snippet)
        try writer.write { db in
            try db.execute(
                sql: """
                    INSERT INTO snippets (id, name, text, keyword, language, created_at, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [snippet.id, name, text, keyword, language, now, now]
            )
        }
        all.append(snippet)
        return snippet
    }

    public func update(_ snippet: Snippet, at now: Date = Date()) throws {
        guard let index = all.firstIndex(where: { $0.id == snippet.id }) else { return }
        try validate(snippet)
        try writer.write { db in
            try db.execute(
                sql: "UPDATE snippets SET name = ?, text = ?, keyword = ?, language = ?, updated_at = ? WHERE id = ?",
                arguments: [snippet.name, snippet.text, snippet.keyword, snippet.language, now, snippet.id]
            )
        }
        all[index] = snippet
    }

    /// The copy has no keyword, because keywords are unique.
    public func duplicate(_ id: String, at now: Date = Date()) throws -> Snippet? {
        guard let original = self[id] else { return nil }
        return try insert(
            name: "\(original.name) Copy", text: original.text, keyword: nil, language: original.language, at: now
        )
    }

    public func delete(_ id: String) throws {
        try writer.write { db in
            try db.execute(sql: "DELETE FROM snippets WHERE id = ?", arguments: [id])
        }
        all.removeAll { $0.id == id }
    }

    private func validate(_ snippet: Snippet) throws {
        guard snippet.text.count <= Self.maxTextLength else { throw SnippetError.textTooLong }
        guard let keyword = snippet.keyword else { return }
        guard Self.isValidKeyword(keyword) else { throw SnippetError.invalidKeyword }
        if let owner = all.first(where: { $0.keyword == keyword && $0.id != snippet.id }) {
            throw SnippetError.keywordTaken(owner: owner.name)
        }
    }
}
