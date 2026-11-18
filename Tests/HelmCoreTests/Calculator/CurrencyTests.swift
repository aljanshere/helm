import Foundation
import GRDB
import Testing
@testable import HelmCore

private let fetchedAt = Date(timeIntervalSince1970: 1_794_960_151)
private let rates = CurrencyRates(
    perDollar: ["USD": 1, "AZN": 1.7, "EUR": 0.8, "CUP": 24], updatedAt: fetchedAt, fetchedAt: fetchedAt
)

struct CurrencyConversionTests {
    static let conversions: [(String, String)] = [
        ("100 usd in azn", "170 AZN"), ("100 USD to AZN", "170 AZN"), ("100usd in Azn", "170 AZN"),
        ("17 azn to usd", "10 USD"), ("1.5 eur in azn", "3.1875 AZN"), ("-8 eur to usd", "-10 USD"),
        ("10 cup in usd", "0.416666666667 USD"), ("1 cup in ml", "240 mL"), ("1e3 usd in azn", "1700 AZN"),
        ("2 eur in usd", "2.5 USD"), ("\(String(repeating: "9", count: 400)) usd in azn", "Too large")
    ]

    static let notCurrency = ["100 usd in xyz", "100 abc to usd", "100 usd into azn", "usd in azn", "100 usd azn"]

    @Test(arguments: conversions) func converts(query: String, answer: String) {
        #expect(Calculator.evaluate(query, rates: rates, now: fetchedAt)?.answer == answer)
    }

    @Test(arguments: notCurrency) func unknownCodeOrShapeShowsNoRow(query: String) {
        #expect(Calculator.evaluate(query, rates: rates, now: fetchedAt) == nil)
    }

    @Test func noCachedRatesShowsNoRow() {
        #expect(Calculator.evaluate("100 usd in azn", rates: nil, now: fetchedAt) == nil)
    }

    @Test func ratesFromTheLastDayCarryNoDateLabel() {
        let result = Calculator.evaluate("100 usd in azn", rates: rates, now: fetchedAt.addingTimeInterval(86_399))
        #expect(result?.note == nil)
    }

    @Test func ratesADayOldAreLabeledWithTheirDate() {
        let result = Calculator.evaluate("100 usd in azn", rates: rates, now: fetchedAt.addingTimeInterval(86_400))
        #expect(result?.answer == "170 AZN")
        #expect(result?.note == "rates from 2026-11-18")
    }

    @Test func rootSearchReadsTheSnapshot() {
        let search = RootSearch(rates: rates)
        guard case .calculator(let result) = search.sections(
            for: "100 usd in azn", items: [], frecency: [:], now: fetchedAt
        ).first?.rows.first?.kind else {
            Issue.record("no Calculator row")
            return
        }
        #expect(result.answer == "170 AZN")
        #expect(RootSearch().sections(for: "100 usd in azn", items: [], frecency: [:], now: fetchedAt).isEmpty)
    }
}

private final class StubHTTP: @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [Result<(Data, Int), any Error>]
    private(set) var calls = 0

    init(_ responses: [Result<(Data, Int), any Error>]) {
        self.responses = responses
    }

    func load(_ request: URLRequest) throws -> (Data, URLResponse) {
        let next = lock.withLock {
            calls += 1
            return responses.count > 1 ? responses.removeFirst() : responses[0]
        }
        let (data, status) = try next.get()
        return (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }

    var fetcher: CurrencyRatesFetcher {
        CurrencyRatesFetcher(attempts: 3, retryDelay: .zero) { try self.load($0) }
    }

    static let payload = Data("""
        {"result":"success","time_last_update_unix":1794873751,"base_code":"USD",
         "rates":{"USD":1,"AZN":1.700728,"EUR":0.85}}
        """.utf8)
}

@MainActor
struct CurrencyRatesRepositoryTests {
    private let database: DatabaseQueue

    init() throws {
        database = try DatabaseQueue()
        try Migrations.migrator.migrate(database)
    }

    @Test func aFetchIsCachedAndReadBackByANewRepository() async throws {
        let http = StubHTTP([.success((StubHTTP.payload, 200))])
        try await CurrencyRatesRepository(database).refreshIfDue(with: http.fetcher, at: fetchedAt)
        let cached = try #require(try CurrencyRatesRepository(database).rates)
        #expect(cached.perDollar == ["USD": 1, "AZN": 1.700728, "EUR": 0.85])
        #expect(cached.updatedAt == Date(timeIntervalSince1970: 1_794_873_751))
        #expect(cached.fetchedAt == fetchedAt)
    }

    @Test func fetchesAtMostOnceADay() async throws {
        let http = StubHTTP([.success((StubHTTP.payload, 200))])
        let repository = try CurrencyRatesRepository(database)
        try await repository.refreshIfDue(with: http.fetcher, at: fetchedAt)
        try await repository.refreshIfDue(with: http.fetcher, at: fetchedAt.addingTimeInterval(86_399))
        #expect(http.calls == 1)
        try await repository.refreshIfDue(with: http.fetcher, at: fetchedAt.addingTimeInterval(86_400))
        #expect(http.calls == 2)
    }

    @Test func offlineKeepsTheCachedRatesWithTheirDate() async throws {
        let repository = try CurrencyRatesRepository(database)
        try await repository.refreshIfDue(with: StubHTTP([.success((StubHTTP.payload, 200))]).fetcher, at: fetchedAt)
        let later = fetchedAt.addingTimeInterval(2 * 86_400)
        let offline = StubHTTP([.failure(URLError(.notConnectedToInternet))])
        await #expect(throws: CurrencyRatesFetchError.self) {
            try await repository.refreshIfDue(with: offline.fetcher, at: later)
        }
        let cached = try CurrencyRatesRepository(database).rates
        let result = Calculator.evaluate("10 usd in azn", rates: cached, now: later)
        #expect(result?.answer == "17.00728 AZN")
        #expect(result?.note == "rates from 2026-11-17")
    }

    @Test func aFailedFetchRetriesAfterAnHourThenWaitsADay() async throws {
        let http = StubHTTP([.failure(URLError(.notConnectedToInternet)), .success((StubHTTP.payload, 200))])
        let fetcher = CurrencyRatesFetcher(attempts: 1, retryDelay: .zero) { try http.load($0) }
        let repository = try CurrencyRatesRepository(database)
        await #expect(throws: CurrencyRatesFetchError.self) {
            try await repository.refreshIfDue(with: fetcher, at: fetchedAt)
        }
        try await repository.refreshIfDue(with: fetcher, at: fetchedAt.addingTimeInterval(3599))
        #expect(http.calls == 1)
        let retry = fetchedAt.addingTimeInterval(3600)
        try await repository.refreshIfDue(with: fetcher, at: retry)
        #expect(http.calls == 2)
        #expect(repository.rates?.fetchedAt == retry)
        try await repository.refreshIfDue(with: fetcher, at: retry.addingTimeInterval(86_399))
        #expect(http.calls == 2)
    }

    @Test func offlineWithNoCacheShowsNoRow() async throws {
        let repository = try CurrencyRatesRepository(database)
        let offline = StubHTTP([.failure(URLError(.notConnectedToInternet))])
        await #expect(throws: CurrencyRatesFetchError.self) {
            try await repository.refreshIfDue(with: offline.fetcher, at: fetchedAt)
        }
        #expect(repository.rates == nil)
        #expect(Calculator.evaluate("10 usd in azn", rates: repository.rates, now: fetchedAt) == nil)
    }
}

struct CurrencyRatesFetcherTests {
    @Test func retriesThenSucceeds() async throws {
        let http = StubHTTP([
            .failure(URLError(.timedOut)), .success((Data(), 503)), .success((StubHTTP.payload, 200))
        ])
        let rates = try await http.fetcher.fetch(at: fetchedAt)
        #expect(rates.perDollar["AZN"] == 1.700728)
        #expect(http.calls == 3)
    }

    @Test func neverReadsTheHTTPCache() async throws {
        let http = StubHTTP([.success((StubHTTP.payload, 200))])
        let fetcher = CurrencyRatesFetcher { request in
            #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
            return try http.load(request)
        }
        _ = try await fetcher.fetch(at: fetchedAt)
        #expect(http.calls == 1)
    }

    @Test func failsWithFullContextAfterTheLastAttempt() async throws {
        let http = StubHTTP([.success((Data(#"{"result":"error","error-type":"unsupported-code"}"#.utf8), 200))])
        let error = await #expect(throws: CurrencyRatesFetchError.self) { try await http.fetcher.fetch(at: fetchedAt) }
        #expect(http.calls == 3)
        #expect(error?.attempts == 3)
        #expect(error?.description.contains("https://open.er-api.com/v6/latest/USD") == true)
        #expect(error?.description.contains("unsupported-code") == true)
    }
}
