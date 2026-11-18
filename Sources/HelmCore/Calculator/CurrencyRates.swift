import Foundation

/// The in-memory snapshot root search reads on every keystroke, so evaluation never touches network or database.
public struct CurrencyRates: Equatable, Sendable {
    /// Units of each currency per one US dollar, keyed by uppercase ISO 4217 code.
    public let perDollar: [String: Double]
    /// When the provider last updated these rates.
    public let updatedAt: Date
    /// When Helm fetched them. Rates are due for a new fetch one day after this.
    public let fetchedAt: Date

    public init(perDollar: [String: Double], updatedAt: Date, fetchedAt: Date) {
        self.perDollar = perDollar
        self.updatedAt = updatedAt
        self.fetchedAt = fetchedAt
    }

    public func isDue(at now: Date) -> Bool {
        now.timeIntervalSince(fetchedAt) >= 86_400
    }

    /// Converts `<number> <code> in|to <code>`. Nil when the query is not that shape or names an unknown code.
    func convert(_ query: String, at now: Date) -> CalcResult? {
        guard let conversion = Conversion(query), let sourceRate = perDollar[conversion.source.uppercased()],
              let targetRate = perDollar[conversion.target.uppercased()], sourceRate > 0 else { return nil }
        let converted = conversion.value / sourceRate * targetRate
        guard converted.isFinite else { return .error(.overflow) }
        return .currency(
            converted, code: conversion.target.uppercased(),
            staleRatesDate: isDue(at: now) ? updatedAt : nil
        )
    }
}
