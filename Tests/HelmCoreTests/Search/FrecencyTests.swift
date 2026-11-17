import Foundation
import HelmCore
import Testing

struct FrecencyTests {
    private let item = ItemID("app:com.apple.Chess")
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 86_400

    private func visits(_ terms: [String], at date: Date) -> FrecencyRecord? {
        terms.reduce(nil as FrecencyRecord?) { record, term in
            FrecencyRecord.visit(record, item: item, term: term, at: date)
        }
    }

    @Test func firstVisitScores101() throws {
        let record = try #require(visits(["c"], at: start))
        #expect(abs(record.score(at: start) - 101) < 1e-9)
    }

    @Test func scoreHalvesAfterTenDays() throws {
        let record = try #require(visits(["c"], at: start))
        #expect(abs(record.score(at: start + 10 * day) - 50.5) < 1e-9)
    }

    @Test func secondVisitAddsOneHundredToTheDecayedScore() throws {
        let sameTime = try #require(visits(["c", "c"], at: start))
        #expect(abs(sameTime.score(at: start) - 201) < 1e-9)

        let first = try #require(visits(["c"], at: start))
        let later = FrecencyRecord.visit(first, item: item, term: "c", at: start + 10 * day)
        #expect(abs(later.score(at: start + 10 * day) - 150.5) < 1e-9)
    }

    @Test func scoreNeverDropsBelowOne() throws {
        let record = try #require(visits(["c"], at: start))
        #expect(record.score(at: start + 400 * day) == 1)
    }

    @Test func termCountsForSeventeenDaysOnly() throws {
        let record = try #require(visits(["chess"], at: start))
        #expect(record.searchTermMatch("chess", at: start + 16 * day) == .exact)
        #expect(record.searchTermMatch("chess", at: start + 17 * day + 1) == nil)
    }

    @Test func keepsTheLastThreeUniqueTerms() throws {
        let record = try #require(visits(["a", "b", "c", "d", "b"], at: start))
        #expect(record.searchTerms == ["c", "d", "b"])
        #expect(record.searchTermMatch("a", at: start) == nil)
    }

    @Test func termMatchesItsPrefixesAndQueriesUpToThreeLettersLonger() throws {
        let record = try #require(visits(["Calc "], at: start))
        #expect(record.searchTerms == ["calc "])
        #expect(record.searchTermMatch("cal", at: start) == .prefix)
        #expect(record.searchTermMatch("calc", at: start) == .prefix)
        #expect(record.searchTermMatch("calc x", at: start) == .prefix)
        #expect(record.searchTermMatch("calc xyz", at: start) == .prefix)
        #expect(record.searchTermMatch("calc wxyz", at: start) == nil)
        #expect(record.searchTermMatch("chess", at: start) == nil)
    }

    @Test func emptySearchTextStoresNoTerm() throws {
        let record = try #require(visits([""], at: start))
        #expect(record.searchTerms.isEmpty)
    }

    @Test func repositoryRoundTripsARecord() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "helm-frecency-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let record = try #require(visits(["c", "ch"], at: start))

        try await FrecencyRepository(HelmDatabase.open(in: folder)).save(record)
        let reopened = try FrecencyRepository(HelmDatabase.open(in: folder)).all()

        #expect(reopened == [item: record])
    }
}
