import Foundation
import HelmCore
import Testing

/// Query and expected first row pairs, ranked by the whole root search with no frecency.
struct MatcherFixtureTests {
    private struct Fixture: Decodable {
        let apps: [[String]]
        let queries: [[String]]
    }

    private static let fixture: Fixture = {
        let url = Bundle.module.url(forResource: "app-queries", withExtension: "json", subdirectory: "Fixtures")
        guard let url, let data = try? Data(contentsOf: url),
              let fixture = try? JSONDecoder().decode(Fixture.self, from: data) else {
            preconditionFailure("Fixtures/app-queries.json is missing or malformed")
        }
        return fixture
    }()

    private static let items = fixture.apps.map { app in
        RootItem(app: AppRecord(
            bundleID: app[1], url: URL(fileURLWithPath: "/Applications/\(app[0]).app"),
            name: app[0], displayName: app[0]
        ))
    }

    private static func failures(_ mode: Matcher.Mode) -> [String] {
        let search = RootSearch(matcher: Matcher(mode: mode))
        return fixture.queries.compactMap { pair in
            let top = search.sections(for: pair[0], items: items, frecency: [:], now: Date()).first?.rows.first?.title
            return top == pair[1] ? nil : "\(pair[0]) gave \(top ?? "nothing"), expected \(pair[1])"
        }
    }

    @Test func fixtureHasAtLeastFortyPairs() {
        #expect(Self.fixture.queries.count >= 40)
    }

    @Test func defaultModeRanksEveryExpectedItemFirst() {
        #expect(Self.failures(Matcher.defaultMode) == [])
    }

    @Test func defaultModePassesTheMostPairs() {
        let passes = Dictionary(uniqueKeysWithValues: Matcher.Mode.allCases.map { mode in
            (mode, Self.fixture.queries.count - Self.failures(mode).count)
        })
        print("fixture passes of \(Self.fixture.queries.count): \(passes.map { "\($0.key)=\($0.value)" }.sorted())")
        #expect(passes.values.allSatisfy { $0 <= passes[Matcher.defaultMode] ?? 0 })
    }

    @Test func oneLetterMatchesWordStartsOnly() {
        let titles = RootSearch().sections(for: "a", items: Self.items, frecency: [:], now: Date())
            .flatMap(\.rows).map(\.title)
        #expect(titles.contains("App Store"))
        #expect(titles.contains("Keychain Access"))
        #expect(!titles.contains("Safari"))
        #expect(!titles.contains("Calculator"))
    }
}
