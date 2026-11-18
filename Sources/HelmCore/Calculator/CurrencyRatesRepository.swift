import Foundation
import GRDB

/// The `currency_rates` table, read once at launch and replaced after each successful daily fetch.
@MainActor
public final class CurrencyRatesRepository {
    private let writer: any DatabaseWriter
    /// The last cached rates, or nil before the first successful fetch.
    public private(set) var rates: CurrencyRates?

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        let rows = try writer.read { db in try Row.fetchAll(db, sql: "SELECT * FROM currency_rates") }
        guard let first = rows.first else { return }
        rates = CurrencyRates(
            perDollar: Dictionary(uniqueKeysWithValues: rows.map { ($0["code"], $0["per_dollar"]) }),
            updatedAt: first["updated_at"], fetchedAt: first["fetched_at"]
        )
    }

    nonisolated static func createTable(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE currency_rates (
                code TEXT NOT NULL PRIMARY KEY,
                per_dollar REAL NOT NULL,
                updated_at TEXT NOT NULL,
                fetched_at TEXT NOT NULL
            ) STRICT, WITHOUT ROWID
            """)
    }

    /// When the last fetch failed, or nil after a success. Kept in memory only, so a relaunch tries at once.
    private var failedAt: Date?

    /// Fetches and caches new rates when the cached ones are a day old or missing, and at most once an hour after
    /// a failed fetch. On failure it throws and keeps the cached rates, which the Calculator row then labels with
    /// their date.
    public func refreshIfDue(with fetcher: CurrencyRatesFetcher, at now: Date = Date()) async throws {
        if let rates, !rates.isDue(at: now) { return }
        if let failedAt, now.timeIntervalSince(failedAt) < 3600 { return }
        let fresh: CurrencyRates
        do {
            fresh = try await fetcher.fetch(at: now)
        } catch {
            failedAt = now
            throw error
        }
        failedAt = nil
        try await writer.write { db in
            try db.execute(sql: "DELETE FROM currency_rates")
            for (code, perDollar) in fresh.perDollar {
                try db.execute(
                    sql: "INSERT INTO currency_rates (code, per_dollar, updated_at, fetched_at) VALUES (?, ?, ?, ?)",
                    arguments: [code, perDollar, fresh.updatedAt, fresh.fetchedAt]
                )
            }
        }
        rates = fresh
    }
}
