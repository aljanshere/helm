import Foundation
import os

public struct CurrencyRatesFetchError: Error, CustomStringConvertible {
    public let url: URL
    public let attempts: Int
    public let underlying: any Error

    public var description: String {
        "Fetching currency rates from \(url) failed after \(attempts) attempts: \(underlying)"
    }
}

/// Fetches USD-based rates from ExchangeRate-API's keyless open endpoint, which lists AZN and updates once a day.
public struct CurrencyRatesFetcher: Sendable {
    public typealias Load = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    static let url = URL(string: "https://open.er-api.com/v6/latest/USD")!

    private let load: Load
    private let attempts: Int
    private let retryDelay: Duration
    private let log = Logger(subsystem: "com.aljan.helm", category: "currency")

    public init(
        attempts: Int = 3, retryDelay: Duration = .seconds(5),
        load: @escaping Load = { try await URLSession.shared.data(for: $0) }
    ) {
        self.attempts = attempts
        self.retryDelay = retryDelay
        self.load = load
    }

    @concurrent public func fetch(at now: Date) async throws -> CurrencyRates {
        var attempt = 1
        while true {
            do {
                return try await fetchOnce(at: now)
            } catch {
                guard attempt < attempts else {
                    throw CurrencyRatesFetchError(url: Self.url, attempts: attempt, underlying: error)
                }
                let reason = String(describing: error)
                log.warning("currency rates attempt \(attempt) failed, retrying: \(reason, privacy: .public)")
                attempt += 1
                try await Task.sleep(for: retryDelay)
            }
        }
    }

    private func fetchOnce(at now: Date) async throws -> CurrencyRates {
        // The endpoint sends max-age=3600, and a cached reply offline would pass as a fresh fetch.
        let request = URLRequest(url: Self.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        let (data, response) = try await load(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw PayloadError.status(status) }
        let payload = try JSONDecoder().decode(RatesPayload.self, from: data)
        guard payload.result == "success" else { throw PayloadError.result(payload.errorType ?? payload.result) }
        guard let updated = payload.timeLastUpdateUnix, let perDollar = payload.rates else {
            throw PayloadError.missingRates
        }
        return CurrencyRates(perDollar: perDollar, updatedAt: Date(timeIntervalSince1970: updated), fetchedAt: now)
    }

    private enum PayloadError: Error {
        case status(Int)
        case result(String)
        case missingRates
    }
}

/// An error response carries only `result` and `error-type`, so the rate fields are optional.
private struct RatesPayload: Decodable {
    let result: String
    let errorType: String?
    let timeLastUpdateUnix: TimeInterval?
    let rates: [String: Double]?

    enum CodingKeys: String, CodingKey {
        case result, rates
        case errorType = "error-type"
        case timeLastUpdateUnix = "time_last_update_unix"
    }
}
