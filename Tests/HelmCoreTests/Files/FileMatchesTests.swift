import Foundation
import HelmCore
import Testing

struct FileMatchesTests {
    private static let home = URL(fileURLWithPath: "/Users/al")

    private static func file(_ path: String, usedDaysAgo days: Double? = nil) -> FileResult {
        FileResult(
            url: URL(fileURLWithPath: path),
            lastUsed: days.map { Date(timeIntervalSince1970: 1_000_000_000 - $0 * 86400) },
            home: home
        )
    }

    private static func names(_ matches: FileMatches) -> [String] {
        matches.rows.map(\.name)
    }

    @Test func rowsThatArriveLaterJoinClosestFirst() {
        var matches = FileMatches(text: "develop")
        // `#expect` cannot call a mutating method, so each `add` result gets its own name first.
        let wide = matches.add([
            Self.file("/Users/al/a/redevelop.txt"), Self.file("/Users/al/a/foo-developer-notes.md")
        ])
        #expect(wide)
        #expect(Self.names(matches) == ["foo-developer-notes.md", "redevelop.txt"])
        let close = matches.add([Self.file("/Users/al/a/developer.md"), Self.file("/Users/al/a/develop.md")])
        #expect(close)
        let exact = matches.add([Self.file("/Users/al/a/Develop")])
        #expect(exact)
        #expect(Self.names(matches) == [
            "Develop", "develop.md", "developer.md", "foo-developer-notes.md", "redevelop.txt"
        ])
    }

    @Test func aPartialPathKeepsTheFilesInThatFolderRankedByTheName() {
        var matches = FileMatches(text: "out/develop")
        _ = matches.add([
            Self.file("/Users/al/out/redevelop.txt"), Self.file("/Users/al/b/develop.md"),
            Self.file("/Users/al/a/out/develop.md"), Self.file("/Users/al/checkout/develop.md")
        ])
        #expect(matches.rows.map(\.url.path) == ["/Users/al/a/out/develop.md", "/Users/al/out/redevelop.txt"])
    }

    @Test func aFileThatArrivesAgainIsListedOnce() {
        var matches = FileMatches(text: "develop")
        let starts = Self.file("/Users/al/a/developer.md")
        let first = matches.add([starts, Self.file("/Users/al/a/redevelop.txt")])
        #expect(first)
        let again = matches.add([starts])
        #expect(!again)
        let mixed = matches.add([starts, Self.file("/Users/al/b/developer.md"), starts])
        #expect(mixed)
        #expect(matches.rows.map(\.url.path) == [
            "/Users/al/a/developer.md", "/Users/al/b/developer.md", "/Users/al/a/redevelop.txt"
        ])
    }

    @Test(arguments: [
        "my develop.txt", "my-develop.txt", "my_develop.txt", "my.develop.txt", "myDevelop.txt", "2develop.txt"
    ])
    func aWordStartBeatsANameThatOnlyHoldsTheText(name: String) {
        var matches = FileMatches(text: "develop")
        // The fuzzy score and the last use order names only inside one closeness.
        _ = matches.add([Self.file("/Users/al/redevelop", usedDaysAgo: 0), Self.file("/Users/al/\(name)")])
        #expect(Self.names(matches) == [name, "redevelop"])
    }

    @Test func aNameThatStartsWithTheTextBeatsAWordStartUsedLater() {
        var matches = FileMatches(text: "do")
        _ = matches.add([Self.file("/Users/al/to-do.md", usedDaysAgo: 0), Self.file("/Users/al/Documents")])
        #expect(Self.names(matches) == ["Documents", "to-do.md"])
    }

    @Test func rowsThatTieStayInTheOrderTheyArrived() {
        var matches = FileMatches(text: "plan")
        let first = (0..<20).map { Self.file("/Users/al/\($0)/plan.md", usedDaysAgo: 2) }
        let later = (20..<40).map { Self.file("/Users/al/\($0)/plan.md", usedDaysAgo: 2) }
        _ = matches.add(first)
        _ = matches.add(later)
        #expect(matches.rows == first + later)
    }

    @Test func pastItsLimitTheClosestRowsStay() {
        var matches = FileMatches(text: "do", limit: 3)
        let wide = matches.add([
            Self.file("/Users/al/a/to-do.md"), Self.file("/Users/al/a/undo.txt"), Self.file("/Users/al/a/redo.txt")
        ])
        #expect(wide)
        let close = matches.add([Self.file("/Users/al/a/Documents"), Self.file("/Users/al/a/do")])
        #expect(close)
        #expect(Self.names(matches) == ["do", "Documents", "to-do.md"])
        // A row that would only join past the limit changes nothing, and a row once dropped does not come back.
        let dropped = matches.add([Self.file("/Users/al/b/undo.txt"), Self.file("/Users/al/a/redo.txt")])
        #expect(!dropped)
        #expect(Self.names(matches) == ["do", "Documents", "to-do.md"])
    }

    @Test func accentsAndCaseDoNotChangeTheCloseness() {
        var matches = FileMatches(text: "resume")
        _ = matches.add([Self.file("/Users/al/my-Résumé.pdf"), Self.file("/Users/al/RÉSUMÉ.pdf")])
        #expect(Self.names(matches) == ["RÉSUMÉ.pdf", "my-Résumé.pdf"])
    }
}
