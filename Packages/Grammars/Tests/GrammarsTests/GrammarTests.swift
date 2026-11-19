import Foundation
import Grammars
import SwiftTreeSitter
import Testing

struct GrammarTests {
    struct Highlight: Equatable, Sendable, CustomStringConvertible {
        let name: String
        let text: String

        var description: String { "\(name) \(text)" }
    }

    private func highlights(_ grammar: Grammar, _ text: String) throws -> [Highlight] {
        let parser = Parser()
        try parser.setLanguage(grammar.language)
        let tree = try #require(parser.parse(text))
        #expect(tree.rootNode?.hasError == false, "\(grammar) parses without errors")
        return try Highlighter(grammar).highlights(in: text)
            .map { Highlight(name: $0.name, text: (text as NSString).substring(with: $0.range)) }
    }

    @Test(arguments: [
        (Grammar.json, #"{"a": 1}"#, Highlight(name: "number", text: "1")),
        (.bash, "echo hi # note", Highlight(name: "comment", text: "# note")),
        (.swift, "let x = 1 // note", Highlight(name: "comment", text: "// note")),
        (.javascript, "const x = 'a'; // note", Highlight(name: "comment", text: "// note")),
        (.typescript, "let x: number = 1;", Highlight(name: "type.builtin", text: "number")),
        (.python, "def f():\n    pass", Highlight(name: "function", text: "f")),
        (.sql, "SELECT id FROM users;", Highlight(name: "keyword", text: "SELECT")),
        (.html, "<p class=\"a\">hi</p>", Highlight(name: "tag", text: "p"))
    ])
    func everyGrammarLoadsAndRunsItsHighlightsQuery(
        _ grammar: Grammar, _ text: String, _ expected: Highlight
    ) throws {
        #expect(try highlights(grammar, text).contains(expected))
    }

    @Test func colorsJSONKeysStringsAndNumbersAroundAPlaceholder() throws {
        let found = try highlights(.json, #"{"name": "{clipboard}", "count": 3}"#)
        #expect(found.contains(Highlight(name: "string.special.key", text: #""name""#)))
        #expect(found.contains(Highlight(name: "string", text: #""{clipboard}""#)))
        #expect(found.contains(Highlight(name: "number", text: "3")))
    }

    @Test func typeScriptAlsoGetsJavaScriptsColors() throws {
        let found = try highlights(.typescript, "const x: number = 'a'; // note")
        #expect(found.contains(Highlight(name: "type.builtin", text: "number")))
        #expect(found.contains(Highlight(name: "keyword", text: "const")))
        #expect(found.contains(Highlight(name: "string", text: "'a'")))
        #expect(found.contains(Highlight(name: "comment", text: "// note")))
    }

    @Test func colorsPythonKeywordsFunctionsStringsAndComments() throws {
        let found = try highlights(.python, "def greet(name):\n    return f\"hi {name}\"  # say hi\n")
        #expect(found.contains(Highlight(name: "keyword", text: "def")))
        #expect(found.contains(Highlight(name: "function", text: "greet")))
        #expect(found.contains(Highlight(name: "comment", text: "# say hi")))
        #expect(found.contains { $0.name == "string" && $0.text.hasPrefix("f\"hi") })
    }
}
