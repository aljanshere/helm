import Foundation
import HelmCore
import Testing

struct FileRankerTests {
    private static let home = URL(fileURLWithPath: "/Users/al")

    private static func file(_ path: String, usedDaysAgo days: Double? = nil) -> FileResult {
        FileResult(
            url: URL(fileURLWithPath: path),
            lastUsed: days.map { Date(timeIntervalSince1970: 1_000_000_000 - $0 * 86400) },
            home: home
        )
    }

    private static func paths(_ results: [FileResult], query: String) -> [String] {
        FileRanker.rank(results, query: query).map(\.url.path)
    }

    @Test func nameMatchBeatsPathMatchEvenWhenUsedLater() {
        let results = [
            Self.file("/Users/al/plan/notes.md", usedDaysAgo: 0),
            Self.file("/Users/al/docs/plan.md", usedDaysAgo: 30)
        ]
        #expect(Self.paths(results, query: "plan") == ["/Users/al/docs/plan.md", "/Users/al/plan/notes.md"])
    }

    @Test func betterNameMatchComesFirst() {
        let results = [Self.file("/Users/al/my-plan-draft.md"), Self.file("/Users/al/plan.md")]
        #expect(Self.paths(results, query: "plan") == ["/Users/al/plan.md", "/Users/al/my-plan-draft.md"])
    }

    @Test func aNameThatIsTheQueryComesFirstEvenWhenUsedEarlier() {
        let results = [
            Self.file("/Users/al/a/my-login.js", usedDaysAgo: 0),
            Self.file("/Users/al/b/npm-login.md", usedDaysAgo: 0),
            Self.file("/Users/al/c/Login.py", usedDaysAgo: 9)
        ]
        #expect(Self.paths(results, query: "login").first == "/Users/al/c/Login.py")
    }

    @Test func theQueryItselfBeatsTheQueryWithAnExtensionAndShorterExtensionsComeFirst() {
        let results = [
            Self.file("/Users/al/web/login.html", usedDaysAgo: 0), Self.file("/Users/al/login.py", usedDaysAgo: 0),
            Self.file("/Users/al/app/login", usedDaysAgo: 5)
        ]
        #expect(Self.paths(results, query: "login") == [
            "/Users/al/app/login", "/Users/al/login.py", "/Users/al/web/login.html"
        ])
    }

    @Test func typoMatchesComeLastWithFewerEditsFirst() {
        let results = [
            Self.file("/Users/al/devalopra", usedDaysAgo: 0), Self.file("/Users/al/Developer", usedDaysAgo: 1),
            Self.file("/Users/al/xdevelopre.md", usedDaysAgo: 9), Self.file("/Users/al/old-developre.txt"),
            Self.file("/Users/al/developre-notes.md")
        ]
        #expect(Self.paths(results, query: "developre") == [
            "/Users/al/developre-notes.md", "/Users/al/old-developre.txt", "/Users/al/xdevelopre.md",
            "/Users/al/Developer", "/Users/al/devalopra"
        ])
    }

    @Test func aTypoMatchOfTheWholeNameBeatsALongerOne() {
        let results = [
            Self.file("/Users/al/applicationState.db", usedDaysAgo: 0), Self.file("/Users/al/Applications")
        ]
        #expect(Self.paths(results, query: "aplications") == [
            "/Users/al/Applications", "/Users/al/applicationState.db"
        ])
    }

    @Test func equalScoresGoToTheMostRecentlyUsed() {
        let results = [
            Self.file("/Users/al/a/plan.md"),
            Self.file("/Users/al/b/plan.md", usedDaysAgo: 9),
            Self.file("/Users/al/c/plan.md", usedDaysAgo: 1)
        ]
        #expect(Self.paths(results, query: "plan") == [
            "/Users/al/c/plan.md", "/Users/al/b/plan.md", "/Users/al/a/plan.md"
        ])
    }

    @Test func fullTiesKeepSpotlightOrder() {
        let results = (0..<20).map { Self.file("/Users/al/\($0)/plan.md", usedDaysAgo: 2) }
        #expect(FileRanker.rank(results, query: "plan") == results)
    }

    @Test func emptyQueryOrdersByLastUsed() {
        let results = [Self.file("/Users/al/old.md", usedDaysAgo: 5), Self.file("/Users/al/new.md", usedDaysAgo: 1)]
        #expect(Self.paths(results, query: "") == ["/Users/al/new.md", "/Users/al/old.md"])
    }

    @Test func recentListsAtMostFiftyNewestFirst() {
        let results = (0..<60).map { Self.file("/Users/al/\($0).md", usedDaysAgo: Double($0) / 10) }
        let recent = FileRanker.recent(results.reversed())
        #expect(recent.map(\.url.path) == (0..<50).map { "/Users/al/\($0).md" })
    }

    @Test(arguments: [
        ("/Users/al/Developer/lab/helm/docs/spec.md", "~/Developer/lab/helm/docs"),
        ("/Users/al/spec.md", "~"),
        ("/Users/alice/spec.md", "/Users/alice"),
        ("/Applications/Safari.app", "/Applications")
    ])
    func parentPathAbbreviatesOnlyTheHomeFolder(path: String, parent: String) {
        let result = Self.file(path)
        #expect(result.parentPath == parent)
        #expect(result.name == URL(fileURLWithPath: path).lastPathComponent)
    }
}
