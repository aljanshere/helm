import Foundation
import SwiftTreeSitter

/// One grammar's parser and compiled highlights query. Each parse starts fresh, so a highlighter holds no text.
public final class Highlighter {
    public struct Highlight: Equatable, Sendable {
        /// A capture name from `highlights.scm`, such as `keyword` or `string.special.key`.
        public let name: String
        /// UTF-16, as `NSString` and `NSTextStorage` count.
        public let range: NSRange
    }

    private let parser = Parser()
    private let query: Query

    public init(_ grammar: Grammar) throws {
        try parser.setLanguage(grammar.language)
        query = try grammar.highlightsQuery()
    }

    /// In document order. Text that does not parse still gets the highlights of the parts that do.
    public func highlights(in text: String) -> [Highlight] {
        guard let tree = parser.parse(text) else { return [] }
        return query.execute(in: tree).resolve(with: .init(string: text)).highlights()
            .map { Highlight(name: $0.name, range: $0.range) }
    }
}
