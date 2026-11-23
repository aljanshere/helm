import Foundation

public enum Calculator {
    /// Returns nil when the query is not a calculation: a lone number or quantity, a non-expression, or incomplete
    /// input. Without `rates` a currency query shows no row. Dates and times read `now` in `timeZone` and are
    /// written for `locale`, which decides 12- or 24-hour clocks.
    public static func evaluate(
        _ query: String, rates: CurrencyRates? = nil, now: Date = Date(), timeZone: TimeZone = .current,
        locale: Locale = .current
    ) -> CalcResult? {
        let date = { DateCalculator.evaluate(query, now: now, timeZone: timeZone, locale: locale) }
        // `2026-12-25` is a date rather than a subtraction.
        if DateToken.containsISODate(query), let result = date() { return result }
        guard let tokens = Lexer.tokens(query), let parsed = Parser.parse(tokens) else {
            return date() ?? ColorFormat.conversion(query) ?? rates?.convert(query, at: now)
        }
        switch parsed.expression {
        case .number, .quantity, .negate(.number), .negate(.quantity): return nil
        case .percent(let rate): if case .number = rate.unsigned { return nil }
        default: break
        }
        do {
            return try Evaluator(ppi: parsed.ppi).result(of: parsed.expression)
        } catch .moduloByZero {
            return nil
        } catch {
            return .error(error)
        }
    }
}

extension Expression {
    /// The expression without its leading minus signs, so `--5%` is a lone rate as `-5%` is; `--4` still answers 4.
    var unsigned: Expression {
        guard case .negate(let operand) = self else { return self }
        return operand.unsigned
    }
}

/// A value in its unit. A plain number has no units; a quantity lists every unit its word can name until an
/// operation with another quantity picks one.
struct Quantity: Equatable, Sendable {
    var value: Double
    var units: [CalcUnit] = []

    /// The value as a plain number: no unit, or a scale such as the `k` in `1.5k`.
    var plain: Double? {
        if units.isEmpty { return value }
        guard let scale = units.first(where: { $0.kind == .scale }), case .linear(let factor) = scale.scale else {
            return nil
        }
        return value * factor
    }
}

struct Evaluator {
    let ppi: Double

    func result(of expression: Expression) throws(CalcError) -> CalcResult {
        if case .convert(let operand, .format(let format)) = expression {
            return try formatted(try number(operand), as: format)
        }
        let quantity = try evaluate(expression)
        if let value = quantity.plain {
            guard value.isFinite else { throw value.isNaN ? .domain : .overflow }
            // A lone `0xff` reads as decimal; `0xff + 1` stays in hex.
            switch expression {
            case .literal, .negate(.literal): return .number(value)
            default: break
            }
            if let base = expression.literalBase, let integer = Int64(exactly: value) { return .based(integer, base) }
            return .number(value)
        }
        guard quantity.value.isFinite else { throw quantity.value.isNaN ? .domain : .overflow }
        let unit = quantity.units[0]
        // `2 GB at 50 Mbps` reads `5 min 20 s`, and a sum of mixed durations such as `2h 30m + 45m` reads
        // `3 hours 15 min`, while `100 ms + 50 ms` stays `150 ms`.
        switch expression {
        case .binary(.at, _, _): return .duration(quantity.value)
        case .binary(let operation, _, _)
            where [.add, .subtract].contains(operation) && unit.kind == .duration && quantity.value >= 0
            && expression.writtenUnits.count > 1:
            return .duration(unit.base(quantity.value, ppi: ppi))
        default: return .quantity(quantity.value, symbol: unit.symbol)
        }
    }

    private func evaluate(_ expression: Expression) throws(CalcError) -> Quantity {
        switch expression {
        case .number(let value), .literal(let value, _):
            return Quantity(value: value)
        case .quantity(let value, let units):
            return Quantity(value: value, units: units)
        case .negate(let operand):
            var quantity = try evaluate(operand)
            quantity.value.negate()
            return quantity
        case .percent(let operand):
            return Quantity(value: try number(operand) / 100)
        case .factorial(let operand):
            return Quantity(value: try Self.factorial(try number(operand)))
        case .binary(let operation, let lhs, let rhs):
            return try binary(operation, lhs, rhs)
        case .call(let function, let argument):
            // `asin(1)` is an angle, so it reads 1.57079632679 rad and converts to degrees.
            let isAngle = [.asin, .acos, .atan].contains(function)
            return Quantity(value: try call(function, argument), units: isAngle ? [Self.radian] : [])
        case .convert(let operand, .units(let targets)):
            return try converted(try evaluate(operand), to: targets)
        case .convert(let operand, .format):
            return Quantity(value: try number(operand))
        }
    }

    private func binary(_ operation: BinaryOperator, _ lhs: Expression, _ rhs: Expression)
        throws(CalcError) -> Quantity {
        switch (operation, rhs) {
        case (.add, .percent(let rate)), (.subtract, .percent(let rate)):
            var base = try evaluate(lhs)
            let change = base.value * (try number(rate)) / 100
            base.value += operation == .add ? change : -change
            return base
        case (.add, _), (.subtract, _):
            return try sum(try evaluate(lhs), try evaluate(rhs), negated: operation == .subtract)
        case (.multiply, _):
            return try product(try evaluate(lhs), try evaluate(rhs))
        case (.divide, _):
            return try quotient(try evaluate(lhs), try evaluate(rhs))
        case (.at, _):
            return try transferTime(try evaluate(lhs), try evaluate(rhs))
        default:
            return Quantity(value: try Self.apply(operation, try number(lhs), try number(rhs)))
        }
    }

    /// Quantities add in the left unit, so `5 km + 300 m` is 5.3 km. A plain number takes the quantity's unit.
    private func sum(_ lhs: Quantity, _ rhs: Quantity, negated: Bool) throws(CalcError) -> Quantity {
        let sign: Double = negated ? -1 : 1
        if let left = lhs.plain, let right = rhs.plain { return Quantity(value: left + sign * right) }
        if let (unit, other) = Self.match(lhs.units, rhs.units) {
            let right = unit.value(fromBase: other.base(rhs.value, ppi: ppi), ppi: ppi)
            return Quantity(value: lhs.value + sign * right, units: [unit])
        }
        if let right = rhs.plain { return Quantity(value: lhs.value + sign * right, units: lhs.units) }
        if let left = lhs.plain { return Quantity(value: left + sign * rhs.value, units: rhs.units) }
        throw .incompatibleUnits
    }

    private func product(_ lhs: Quantity, _ rhs: Quantity) throws(CalcError) -> Quantity {
        if let left = lhs.plain { return Quantity(value: left * rhs.value, units: rhs.units) }
        if let right = rhs.plain { return Quantity(value: lhs.value * right, units: lhs.units) }
        throw .incompatibleUnits
    }

    /// A quantity over a number keeps its unit; two quantities of one kind give their ratio.
    private func quotient(_ lhs: Quantity, _ rhs: Quantity) throws(CalcError) -> Quantity {
        if let right = rhs.plain {
            guard right != 0 else { throw .divisionByZero }
            return Quantity(value: lhs.value / right, units: lhs.units)
        }
        guard lhs.plain == nil else { throw .incompatibleUnits }
        if let (unit, other) = Self.match(lhs.units, rhs.units) {
            let divisor = other.base(rhs.value, ppi: ppi)
            guard divisor != 0 else { throw .divisionByZero }
            return Quantity(value: unit.base(lhs.value, ppi: ppi) / divisor)
        }
        if let speed = try Self.speed(lhs, rhs) { return speed }
        return try transferTime(lhs, rhs)
    }

    /// `100 m / 10 s` reads `10 m/s`, `100 km / 2 h` reads `50 km/h`.
    private static func speed(_ distance: Quantity, _ time: Quantity) throws(CalcError) -> Quantity? {
        guard let length = distance.units.first, length.kind == .length, case .linear(let meters) = length.scale,
              let duration = time.units.first(where: { $0.kind == .duration }),
              case .linear(let seconds) = duration.scale else { return nil }
        guard time.value != 0 else { throw .divisionByZero }
        let symbol = "\(length.symbol)/\(shortDurations[duration.symbol] ?? duration.symbol)"
        let unit = CalcUnit(symbol: symbol, kind: .speed, scale: .linear(meters / seconds))
        return Quantity(value: distance.value / time.value, units: [unit])
    }

    private static let shortDurations = ["hours": "h", "days": "d", "weeks": "wk", "months": "mo", "years": "yr"]

    /// `2 GB at 50 Mbps` and `2 GB / 50 Mbps`: the time a transfer of that size takes at that rate.
    private func transferTime(_ size: Quantity, _ rate: Quantity) throws(CalcError) -> Quantity {
        guard let sizeUnit = size.units.first(where: { $0.kind == .data }),
              let rateUnit = rate.units.first(where: { $0.kind == .dataRate }) else { throw .incompatibleUnits }
        let bitsPerSecond = rateUnit.base(rate.value, ppi: ppi)
        guard bitsPerSecond != 0 else { throw .divisionByZero }
        return Quantity(value: sizeUnit.base(size.value, ppi: ppi) / bitsPerSecond, units: [Self.second])
    }

    /// A plain number takes the target unit, so `100 in m` reads 100 m.
    private func converted(_ quantity: Quantity, to targets: [CalcUnit]) throws(CalcError) -> Quantity {
        if let (unit, target) = Self.match(quantity.units, targets) {
            let value = target.value(fromBase: unit.base(quantity.value, ppi: ppi), ppi: ppi)
            return Quantity(value: value, units: [target])
        }
        guard let value = quantity.plain, let target = targets.first(where: { $0.kind != .scale }) else {
            throw .incompatibleUnits
        }
        return Quantity(value: value, units: [target])
    }

    private func number(_ expression: Expression) throws(CalcError) -> Double {
        guard let value = try evaluate(expression).plain else { throw .incompatibleUnits }
        return value
    }

    private func call(_ function: MathFunction, _ argument: Expression) throws(CalcError) -> Double {
        let quantity = try evaluate(argument)
        let value: Double
        // `sin(90 deg)` reads the angle in radians.
        if [.sin, .cos, .tan].contains(function), let angle = quantity.units.first(where: { $0.kind == .angle }) {
            value = angle.base(quantity.value, ppi: ppi)
        } else if let plain = quantity.plain {
            value = plain
        } else {
            throw .incompatibleUnits
        }
        if function == .factorial { return try Self.factorial(value) }
        let result = Self.apply(function, value)
        // A finite input with a non-finite result is outside the domain (sqrt(-1), log(0)) or too large (sinh(1000)).
        guard result.isFinite || !value.isFinite else {
            throw result.isNaN || function == .log || function == .naturalLog ? .domain : .overflow
        }
        return result
    }

    private func formatted(_ value: Double, as format: NumberFormat) throws(CalcError) -> CalcResult {
        guard value.isFinite else { throw value.isNaN ? .domain : .overflow }
        switch format {
        case .decimal: return .number(value)
        case .scientific: return .scientific(value)
        case .percent: return .quantity(value * 100, symbol: "%")
        case .base(let base):
            guard value == value.rounded() else { throw .domain }
            guard let integer = Int64(exactly: value) else { throw .overflow }
            return .based(integer, base)
        }
    }

    /// The first pair of units of one kind, most likely first on both sides. On the left `m` is only a meter, so
    /// `100 m / 10 s` is a speed and `10 m in s` an error, while `10 min + 20 m` adds minutes.
    private static func match(_ lhs: [CalcUnit], _ rhs: [CalcUnit]) -> (CalcUnit, CalcUnit)? {
        for left in lhs where left.kind != .scale && !(left.kind == .duration && lhs.first?.kind == .length) {
            if let right = rhs.first(where: { $0.kind == left.kind }) { return (left, right) }
        }
        return nil
    }

    private static let second = Units.named("s")![0]
    private static let radian = Units.named("rad")![0]

    private static func factorial(_ value: Double) throws(CalcError) -> Double {
        guard value >= 0, value == value.rounded() else { throw .domain }
        guard value <= 170 else { throw .overflow }
        return (0..<Int(value)).reduce(1.0) { $0 * Double($1 + 1) }
    }

    private static func apply(_ operation: BinaryOperator, _ lhs: Double, _ rhs: Double) throws(CalcError) -> Double {
        switch operation {
        case .bitAnd, .bitOr, .bitXor, .shiftLeft, .shiftRight:
            return try bitwise(operation, try integer(lhs), try integer(rhs))
        case .root:
            return try root(lhs, of: rhs)
        case .log:
            guard lhs > 0, lhs != 1, rhs > 0 else { throw .domain }
            return log(rhs) / log(lhs)
        case .at:
            throw .incompatibleUnits
        default:
            return try arithmetic(operation, lhs, rhs)
        }
    }

    private static func arithmetic(_ operation: BinaryOperator, _ lhs: Double, _ rhs: Double)
        throws(CalcError) -> Double {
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
        default:
            throw .incompatibleUnits
        }
    }

    private static func root(_ index: Double, of radicand: Double) throws(CalcError) -> Double {
        guard index != 0 else { throw .domain }
        // An odd root of a negative number is real: root 3 (-27) is -3.
        if radicand < 0, let whole = Int64(exactly: index), whole % 2 != 0 {
            return -pow(-radicand, 1 / index)
        }
        return pow(radicand, 1 / index)
    }

    /// Bitwise operators take whole numbers up to 2^53, where a Double is exact.
    private static func integer(_ value: Double) throws(CalcError) -> Int64 {
        guard value == value.rounded(), abs(value) <= 0x1p53 else { throw .domain }
        return Int64(value)
    }

    private static func bitwise(_ operation: BinaryOperator, _ lhs: Int64, _ rhs: Int64) throws(CalcError) -> Double {
        switch operation {
        case .bitAnd: return Double(lhs & rhs)
        case .bitOr: return Double(lhs | rhs)
        case .bitXor: return Double(lhs ^ rhs)
        case .shiftRight:
            guard rhs >= 0 else { throw .domain }
            return Double(lhs >> min(rhs, 63))
        default:
            guard rhs >= 0 else { throw .domain }
            guard lhs != 0 else { return 0 }
            let (shifted, overflow) = lhs.multipliedReportingOverflow(by: rhs < 62 ? 1 << rhs : Int64.max)
            guard !overflow, rhs < 62 else { throw .overflow }
            return Double(shifted)
        }
    }

    /// Single-argument functions. `factorial` and `root` have their own rules.
    private static let functions: [MathFunction: @Sendable (Double) -> Double] = [
        .sqrt: { $0.squareRoot() }, .cbrt: { Foundation.cbrt($0) }, .log: { log10($0) }, .naturalLog: { log($0) },
        .abs: { Swift.abs($0) }, .round: { $0.rounded() }, .floor: { $0.rounded(.down) }, .ceil: { $0.rounded(.up) },
        .sin: { snapped(sin($0)) }, .cos: { snapped(cos($0)) }, .tan: { snapped(tan($0)) },
        .asin: { asin($0) }, .acos: { acos($0) }, .atan: { atan($0) },
        .sinh: { sinh($0) }, .cosh: { cosh($0) }, .tanh: { tanh($0) }
    ]

    private static func apply(_ function: MathFunction, _ value: Double) -> Double {
        functions[function]?(value) ?? .nan
    }

    /// `sin(pi)` is 1.2e-16 in binary floating point; users expect 0.
    private static func snapped(_ value: Double) -> Double {
        (value * 1e15).rounded() / 1e15
    }
}
