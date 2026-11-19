import Foundation
import SwiftTreeSitter
import TreeSitterBash
import TreeSitterHTML
import TreeSitterJavaScript
import TreeSitterJSON
import TreeSitterPython
import TreeSitterSQL
import TreeSitterSwift
import TreeSitterTypeScript

/// The tree-sitter grammars that color code snippets.
public enum Grammar: String, CaseIterable, Sendable {
    case json, bash, swift, javascript, typescript, python, sql, html

    public var language: Language {
        switch self {
        case .json: Language(tree_sitter_json())
        case .bash: Language(tree_sitter_bash())
        case .swift: Language(tree_sitter_swift())
        case .javascript: Language(tree_sitter_javascript())
        case .typescript: Language(tree_sitter_typescript())
        case .python: Language(tree_sitter_python())
        case .sql: Language(tree_sitter_sql())
        case .html: Language(tree_sitter_html())
        }
    }

    /// Compiles the grammar's own `highlights.scm`. Compiling takes milliseconds, so callers keep the result.
    /// TypeScript's query covers only what TypeScript adds, so it runs together with JavaScript's, as upstream ships
    /// them; its own patterns come first and win.
    public func highlightsQuery() throws -> Query {
        let sources = self == .typescript ? [self, .javascript] : [self]
        let data = try sources.reduce(into: Data()) { data, grammar in
            data.append(try grammar.ownHighlights())
            data.append(Data("\n".utf8))
        }
        return try Query(language: language, data: data)
    }

    private func ownHighlights() throws -> Data {
        guard let url = Bundle.module.url(
            forResource: "highlights", withExtension: "scm", subdirectory: "Queries/\(rawValue)"
        ) else { throw MissingQuery(grammar: self) }
        return try Data(contentsOf: url)
    }
}

public struct MissingQuery: Error {
    public let grammar: Grammar
}
