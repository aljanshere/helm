import Foundation

public enum CalcError: Error, Equatable, Sendable {
    case divisionByZero
    case domain
    case overflow
    case incompatibleUnits
    /// `Calculator.evaluate` shows no row for `x mod 0`, so this never reaches an answer.
    case moduloByZero
}

public enum CalcResult: Equatable, Sendable {
    case number(Double)
    case quantity(Double, symbol: String)
    /// `staleRatesDate` is the provider's update time when the daily fetch has not succeeded for a day.
    case currency(Double, code: String, staleRatesDate: Date?)
    case error(CalcError)

    public var answer: String {
        switch self {
        case .number(let value): Self.format(value)
        case .quantity(let value, let symbol), .currency(let value, let symbol, _): "\(Self.format(value)) \(symbol)"
        case .error(.divisionByZero), .error(.moduloByZero): "Division by zero"
        case .error(.domain): "Undefined"
        case .error(.overflow): "Too large"
        case .error(.incompatibleUnits): "Units do not match"
        }
    }

    /// What Copy Answer copies. An error has no answer, so it copies nothing.
    public var copyableAnswer: String? {
        if case .error = self { return nil }
        return answer
    }

    /// The row's secondary text, such as "rates from 2026-11-17" for currency read from an old cache.
    public var note: String? {
        guard case .currency(_, _, let date?) = self else { return nil }
        return "rates from \(date.formatted(.iso8601.year().month().day()))"
    }

    /// Whole numbers up to 2^53 are exact, so Copy Answer copies every digit. Larger ones are never exact,
    /// so they keep the 15 digits a Double holds. Fractions keep 12 significant digits, which hides
    /// binary rounding noise, so `sqrt(2)^2` reads `2`.
    private static func format(_ value: Double) -> String {
        guard value == value.rounded() else { return String(format: "%.12g", value) }
        guard abs(value) <= 0x1p53 else { return String(format: "%.15g", value) }
        return String(Int64(value))
    }
}
