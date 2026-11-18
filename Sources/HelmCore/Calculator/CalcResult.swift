import Foundation

public enum CalcError: Error, Equatable, Sendable {
    case divisionByZero
    case domain
    case overflow
    case incompatibleUnits
}

public enum CalcResult: Equatable, Sendable {
    case number(Double)
    case quantity(Double, symbol: String)
    case error(CalcError)

    public var answer: String {
        switch self {
        case .number(let value): Self.format(value)
        case .quantity(let value, let symbol): "\(Self.format(value)) \(symbol)"
        case .error(.divisionByZero): "Division by zero"
        case .error(.domain): "Undefined"
        case .error(.overflow): "Too large"
        case .error(.incompatibleUnits): "Units do not match"
        }
    }

    /// 12 significant digits hide binary rounding noise, so `sqrt(2)^2` reads `2`.
    private static func format(_ value: Double) -> String {
        String(format: "%.12g", value == 0 ? 0 : value)
    }
}
