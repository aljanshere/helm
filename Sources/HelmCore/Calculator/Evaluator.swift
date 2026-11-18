import Foundation

public enum Calculator {
    /// Returns nil when the query is not a calculation: a lone number, a non-expression, or incomplete input.
    /// Without `rates` a currency query shows no row.
    public static func evaluate(_ query: String, rates: CurrencyRates? = nil, now: Date = Date()) -> CalcResult? {
        if let conversion = Units.convert(query) ?? rates?.convert(query, at: now) { return conversion }
        guard let tokens = Lexer.tokens(query), let expression = Parser.parse(tokens) else { return nil }
        switch expression {
        case .number, .negate(.number): return nil
        default: break
        }
        do {
            return .number(try Evaluator.value(of: expression))
        } catch .moduloByZero {
            return nil
        } catch {
            return .error(error)
        }
    }
}

enum Evaluator {
    static func value(of expression: Expression) throws(CalcError) -> Double {
        let result = try evaluate(expression)
        guard result.isFinite else { throw result.isNaN ? .domain : .overflow }
        return result
    }

    private static func evaluate(_ expression: Expression) throws(CalcError) -> Double {
        switch expression {
        case .number(let value):
            return value
        case .negate(let operand):
            return -(try evaluate(operand))
        case .percent(let operand):
            return try evaluate(operand) / 100
        case .binary(.add, let lhs, .percent(let rate)):
            let base = try evaluate(lhs)
            return base + base * (try evaluate(rate)) / 100
        case .binary(.subtract, let lhs, .percent(let rate)):
            let base = try evaluate(lhs)
            return base - base * (try evaluate(rate)) / 100
        case .binary(let operation, let lhs, let rhs):
            return try apply(operation, try evaluate(lhs), try evaluate(rhs))
        case .call(let function, let argument):
            let value = try evaluate(argument)
            let result = apply(function, value)
            // A finite input with a non-finite result is outside the domain: sqrt(-1), log(0), ln(-5).
            guard result.isFinite || !value.isFinite else { throw .domain }
            return result
        }
    }

    private static func apply(_ operation: BinaryOperator, _ lhs: Double, _ rhs: Double) throws(CalcError) -> Double {
        switch operation {
        case .add: return lhs + rhs
        case .subtract: return lhs - rhs
        case .multiply: return lhs * rhs
        case .divide:
            guard rhs != 0 else { throw .divisionByZero }
            return lhs / rhs
        case .remainder:
            guard rhs != 0 else { throw .moduloByZero }
            // Truncating remainder: the result takes the sign of the dividend, so -7 mod 3 is -1.
            return lhs.truncatingRemainder(dividingBy: rhs)
        case .power:
            // 0^-1 is 1/0.
            guard lhs != 0 || rhs >= 0 else { throw .divisionByZero }
            return pow(lhs, rhs)
        }
    }

    private static func apply(_ function: MathFunction, _ value: Double) -> Double {
        switch function {
        case .sqrt: return value.squareRoot()
        case .log: return log10(value)
        case .naturalLog: return log(value)
        case .abs: return Swift.abs(value)
        case .round: return value.rounded()
        case .floor: return value.rounded(.down)
        case .ceil: return value.rounded(.up)
        case .sin: return snapped(sin(value))
        case .cos: return snapped(cos(value))
        case .tan: return snapped(tan(value))
        }
    }

    /// `sin(pi)` is 1.2e-16 in binary floating point; users expect 0.
    private static func snapped(_ value: Double) -> Double {
        (value * 1e15).rounded() / 1e15
    }
}
