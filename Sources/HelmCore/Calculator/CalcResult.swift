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
    /// `255 in hex`.
    case based(Int64, NumberBase)
    /// `123456 in sci`.
    case scientific(Double)
    /// Seconds, written in days, hours, minutes, and seconds: `2 GB at 50 Mbps` reads `5 min 20 s`.
    case duration(Double)
    /// `staleRatesDate` is the provider's update time when the daily fetch has not succeeded for a day.
    case currency(Double, code: String, staleRatesDate: Date?)
    /// A time, a date, or a span of days, already written in the user's locale, with the line under it:
    /// `time in Tokyo` reads `3:14 PM` over `GMT+9`, `days until 1 Jan` reads `41 days` over the date.
    case dateTime(String, note: String)
    /// `#ff6363 in rgb` reads `rgb(255, 99, 99)`.
    case color(ColorValue, ColorFormat)
    case error(CalcError)

    public var answer: String {
        switch self {
        case .number(let value): Self.format(value)
        case .quantity(let value, let symbol): Self.quantity(value, symbol)
        case .currency(let value, let code, _): "\(Self.format(value)) \(code)"
        case .based(let value, let base): Self.format(value, base)
        case .scientific(let value): Self.scientific(value)
        case .duration(let seconds): Self.duration(seconds)
        case .dateTime(let text, _): text
        case .color(let color, let format): format.text(of: color)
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
        switch self {
        case .currency(_, _, let date?): "rates from \(date.formatted(.iso8601.year().month().day()))"
        case .dateTime(_, let note): note
        default: nil
        }
    }

    /// Whole numbers up to 2^53 are exact, so Copy Answer copies every digit. Larger ones are never exact,
    /// so they keep the 15 digits a Double holds. Fractions keep 12 significant digits, which hides
    /// binary rounding noise, so `sqrt(2)^2` reads `2`.
    private static func format(_ value: Double) -> String {
        guard value == value.rounded() else { return String(format: "%.12g", value) }
        guard abs(value) <= 0x1p53 else { return String(format: "%.15g", value) }
        return String(Int64(value))
    }

    /// Screen units, the degree sign, and the percent sign follow the number with no space: `16px`, `90°`, `50%`.
    private static let attachedSymbols: Set = ["px", "em", "rem", "dp", "°", "%"]

    /// Duration units written as words: `1.5 hours`, `1 day`.
    private static let wordSymbols: Set = ["hours", "days", "weeks", "months", "years"]

    private static func quantity(_ value: Double, _ symbol: String) -> String {
        if attachedSymbols.contains(symbol) { return format(value) + symbol }
        if value == 1, wordSymbols.contains(symbol) { return "1 \(symbol.dropLast())" }
        return "\(format(value)) \(symbol)"
    }

    /// Under a minute keeps the fraction (`0.5 s`); longer spans round to whole seconds: `3 hours 15 min`.
    private static func duration(_ seconds: Double) -> String {
        guard seconds >= 60 else { return "\(format(seconds)) s" }
        var remaining = seconds.rounded()
        let parts: [(String, Double)] = [("days", 86_400), ("hours", 3600), ("min", 60), ("s", 1)]
        return parts.compactMap { symbol, length in
            let count = (remaining / length).rounded(.down)
            remaining -= count * length
            return count > 0 ? quantity(count, symbol) : nil
        }.joined(separator: " ")
    }

    private static func format(_ value: Int64, _ base: NumberBase) -> String {
        let (prefix, radix) = switch base {
        case .binary: ("0b", 2)
        case .octal: ("0o", 8)
        case .hexadecimal: ("0x", 16)
        }
        let digits = String(value.magnitude, radix: radix, uppercase: true)
        return (value < 0 ? "-" : "") + prefix + digits
    }

    /// `1.23456e5`: the mantissa keeps up to 12 significant digits, like other fractions.
    private static func scientific(_ value: Double) -> String {
        guard value != 0 else { return "0e0" }
        let exponent = Int(log10(abs(value)).rounded(.down))
        var mantissa = value / pow(10, Double(exponent))
        var power = exponent
        if abs(mantissa) >= 10 { mantissa /= 10; power += 1 }
        return "\(String(format: "%.12g", mantissa))e\(power)"
    }
}
