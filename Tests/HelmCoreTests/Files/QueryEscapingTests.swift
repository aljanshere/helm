import HelmCore
import Testing

struct QueryEscapingTests {
    @Test(arguments: [
        ("spec.md", #"kMDItemFSName == "*spec.md*"cd"#),
        (#"a"b"#, #"kMDItemFSName == "*a\"b*"cd"#),
        (#"a\b"#, #"kMDItemFSName == "*a\\b*"cd"#),
        ("a*b", #"kMDItemFSName == "*a\*b*"cd"#),
        ("a?b", #"kMDItemFSName == "*a\?b*"cd"#),
        (#"\""#, #"kMDItemFSName == "*\\\"*"cd"#),
        ("résumé 2026", #"kMDItemFSName == "*résumé 2026*"cd"#),
        ("  notes  ", #"kMDItemFSName == "*notes*"cd"#)
    ])
    func buildsPredicate(text: String, predicate: String) {
        #expect(QueryEscaping.fileNamePredicate(for: text) == predicate)
    }

    @Test(arguments: ["", "   "])
    func blankTextHasNoPredicate(_ text: String) {
        #expect(QueryEscaping.fileNamePredicate(for: text) == nil)
    }

    @Test func asksForTheClosestNamesFirst() {
        #expect(QueryEscaping.fileNamePredicates(for: #" a"b "#) == [
            #"kMDItemFSName == "a\"b"cd || kMDItemFSName == "a\"b.*"cd"#,
            #"kMDItemFSName == "a\"b*"cd"#,
            #"kMDItemFSName == "a\"b*"cdw"#,
            #"kMDItemFSName == "*a\"b*"cd"#
        ])
        #expect(QueryEscaping.fileNamePredicates(for: "  ") == nil)
    }
}
