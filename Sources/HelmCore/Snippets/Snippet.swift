import Foundation

/// Picks the code colors in the editor and detail pane; raw values are the strings in `snippets.language`.
public enum SnippetLanguage: String, CaseIterable, Sendable {
    case plain, json, shell, swift, javascript, typescript, python, sql, html
}

public struct Snippet: Equatable, Sendable {
    public let id: String
    public var name: String
    public var text: String
    /// Typing this in any app replaces it with the expanded text; nil means the snippet only pastes from search.
    public var keyword: String?
    public var language: SnippetLanguage

    public init(id: String, name: String, text: String, keyword: String? = nil, language: SnippetLanguage = .plain) {
        self.id = id
        self.name = name
        self.text = text
        self.keyword = keyword
        self.language = language
    }
}
