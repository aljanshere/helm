indirect enum Expression: Equatable, Sendable {
    case number(Double)
    case literal(Double, NumberBase)
    /// A number with every unit its word can name, most likely first.
    case quantity(Double, [CalcUnit])
    case negate(Expression)
    case percent(Expression)
    case factorial(Expression)
    case binary(BinaryOperator, Expression, Expression)
    case call(MathFunction, Expression)
    case convert(Expression, Target)
}

enum BinaryOperator: Sendable {
    case add, subtract, multiply, divide, remainder, power, bitAnd, bitOr, bitXor, shiftLeft, shiftRight
    /// A data size at a data rate is the time the transfer takes.
    case at
    /// `root 3 (27)` and `log 2 (8)`: the left side is the index or the base.
    case root, log
}

enum Target: Equatable, Sendable {
    case units([CalcUnit])
    case format(NumberFormat)
}

struct ParsedQuery: Equatable, Sendable {
    let expression: Expression
    /// Pixels per inch for screen units, from a trailing `at <n> ppi`.
    let ppi: Double
}

/// query          := sentence | bitOr "ways"? (("in" | "to" | "as") target)? ("at" number "ppi")?
///                   sentence is a percent sentence (see the extension below); "ways" ends a split
/// bitOr          := bitXor ("|" bitXor)*
/// bitXor         := bitAnd ("xor" bitAnd)*
/// bitAnd         := shift ("&" shift)*
/// shift          := additive (("<<" | ">>") additive)*
/// additive       := multiplicative (("+" | "-") multiplicative)*      words: plus, minus, and
/// multiplicative := unary (("*" | "/" | "mod" | "%" | "at") unary | "of" unary | "@2x" | implicit)*
///                   words: x, times, divided by; "of" only after a percent; implicit is a "(", constant, or
///                   function operand with no operator
/// unary          := "-" unary | postfix
/// postfix        := power "%"?   "%" is a percent unless an operand follows it, then it is modulo
/// power          := factorial ("^" unary)?
/// factorial      := primary "!"*
/// primary        := quantity quantity* | literal | constant | "(" bitOr ")" | function number? "(" bitOr ")"
///                 | function power      `sqrt 16`, `sin 45°`; `log 100` reads its number as the argument
///                 | "root" number "of" unary
///                   further quantities only after a quantity: `1 m 20 cm`
/// quantity       := number unit?     unit is a unit word, "sq"/"cu" and a length, or "in" when not a conversion
struct Parser {
    private let tokens: [Token]
    private var position = 0
    private var depth = 0

    static func parse(_ tokens: [Token]) -> ParsedQuery? {
        var parser = Parser(tokens: tokens)
        if let sentence = parser.percentSentence() { return ParsedQuery(expression: sentence, ppi: 96) }
        parser.position = 0
        guard var expression = parser.bitOr() else { return nil }
        if parser.next == .ways, case .binary(.divide, _, _) = expression { parser.position += 1 }
        if let next = parser.next, next == .convert || next == .keywordIn {
            guard let (target, end) = parser.target(at: parser.position + 1) else { return nil }
            expression = .convert(expression, target)
            parser.position = end
        }
        var ppi = 96.0
        if let density = parser.ppiClause(at: parser.position) {
            ppi = density
            parser.position += 3
        }
        guard parser.position == tokens.count, ppi > 0 else { return nil }
        return ParsedQuery(expression: expression, ppi: ppi)
    }

    private init(tokens: [Token]) { self.tokens = tokens }

    private var next: Token? { token(at: position) }

    private func token(at index: Int) -> Token? { index < tokens.count ? tokens[index] : nil }

    private mutating func bitOr() -> Expression? {
        binaryLevel(Self.bitOrOperators) { $0.bitXor() }
    }

    private mutating func bitXor() -> Expression? {
        binaryLevel(Self.bitXorOperators) { $0.bitAnd() }
    }

    private mutating func bitAnd() -> Expression? {
        binaryLevel(Self.bitAndOperators) { $0.shift() }
    }

    private mutating func shift() -> Expression? {
        binaryLevel(Self.shiftOperators) { $0.additive() }
    }

    private mutating func additive() -> Expression? {
        binaryLevel(Self.additiveOperators) { $0.multiplicative() }
    }

    private static let bitOrOperators: [Token: BinaryOperator] = [.bitOr: .bitOr]
    private static let bitXorOperators: [Token: BinaryOperator] = [.bitXor: .bitXor]
    private static let bitAndOperators: [Token: BinaryOperator] = [.bitAnd: .bitAnd]
    private static let shiftOperators: [Token: BinaryOperator] = [.shiftLeft: .shiftLeft, .shiftRight: .shiftRight]
    private static let additiveOperators: [Token: BinaryOperator] = [.plus: .add, .minus: .subtract]

    private mutating func binaryLevel(
        _ operators: [Token: BinaryOperator], operand: (inout Parser) -> Expression?
    ) -> Expression? {
        guard var lhs = operand(&self) else { return nil }
        while let token = next, let operation = operators[token] {
            position += 1
            guard let rhs = operand(&self) else { return nil }
            lhs = .binary(operation, lhs, rhs)
        }
        return lhs
    }

    private mutating func multiplicative() -> Expression? {
        guard var lhs = unary() else { return nil }
        while let token = next, case let (operation, hasOperatorToken)? = Self.multiplicativeOperation(token) {
            if case .density(let factor) = token {
                position += 1
                lhs = .binary(.multiply, lhs, .number(factor))
                continue
            }
            if token == .percentOf {
                guard case .percent = lhs else { return nil }
                // `5% of what is 6` is a percent sentence.
                if self.token(at: position + 1) == .what { break }
            }
            if token == .at, ppiClause(at: position) != nil { break }
            if hasOperatorToken { position += 1 }
            guard let rhs = unary() else { return nil }
            lhs = .binary(operation, lhs, rhs)
        }
        return lhs
    }

    /// Implicit multiplication has no operator token: the right operand starts at the token itself.
    private static func multiplicativeOperation(_ token: Token) -> (BinaryOperator, hasOperatorToken: Bool)? {
        switch token {
        case .times, .percentOf, .density: (.multiply, true)
        case .divide: (.divide, true)
        case .modulo, .percent: (.remainder, true)
        case .at: (.at, true)
        case .leftParen, .constant, .function: (.multiply, false)
        default: nil
        }
    }

    private mutating func unary() -> Expression? {
        guard next == .minus else { return postfix() }
        position += 1
        guard let operand = nested({ $0.unary() }) else { return nil }
        if case .percent(let rate) = operand { return .percent(.negate(rate)) }
        return .negate(operand)
    }

    private mutating func postfix() -> Expression? {
        guard let base = power() else { return nil }
        guard next == .percent, !startsOperand(position + 1) else { return base }
        position += 1
        return .percent(base)
    }

    private func startsOperand(_ index: Int) -> Bool {
        switch token(at: index) {
        case .number, .literal, .constant, .leftParen, .function: true
        default: false
        }
    }

    private mutating func power() -> Expression? {
        guard var base = primary() else { return nil }
        while next == .factorial {
            position += 1
            base = .factorial(base)
        }
        guard next == .power else { return base }
        position += 1
        return nested { $0.unary() }.map { .binary(.power, base, $0) }
    }

    private mutating func primary() -> Expression? {
        switch next {
        case .number:
            return quantities()
        case .constant(let value):
            position += 1
            return .number(value)
        case .literal(let value, let base):
            position += 1
            return .literal(value, base)
        case .leftParen:
            position += 1
            return parenthesized()
        case .function(let function):
            position += 1
            return call(function)
        default:
            return nil
        }
    }

    /// `1 m 20 cm` adds its parts. A bare number after a quantity, as in `2 km 3`, is no calculation.
    private mutating func quantities() -> Expression? {
        guard var lhs = quantity() else { return nil }
        while case .quantity = lhs.lastQuantity, case .number = next, unit(at: position + 1) != nil {
            guard let rhs = quantity() else { return nil }
            // The first part takes the kind of the next one, so the `m` of `5m 30s` is a minute.
            if case .quantity(let value, let units) = lhs, case .quantity(_, let next) = rhs,
               let kind = next.first?.kind, units.contains(where: { $0.kind == kind }) {
                lhs = .quantity(value, units.filter { $0.kind == kind })
            }
            lhs = .binary(.add, lhs, rhs)
        }
        return lhs
    }

    private mutating func quantity() -> Expression? {
        guard case .number(let value) = next else { return nil }
        position += 1
        guard let (units, end) = unit(at: position) else { return .number(value) }
        position = end
        return .quantity(value, units)
    }

    private mutating func call(_ function: MathFunction) -> Expression? {
        var index: Expression?
        if function == .root || function == .log, case .number(let value) = next {
            position += 1
            index = .number(value)
        }
        // `root 3 of 27`.
        if function == .root, let index, next == .percentOf {
            position += 1
            return nested { $0.unary() }.map { .binary(.root, index, $0) }
        }
        // `sqrt 16`, `sin 45°`, and `log 100` take one operand without parentheses.
        guard next == .leftParen else {
            if function == .log, let index { return .call(.log, index) }
            guard function != .root else { return nil }
            return nested { $0.power() }.map { .call(function, $0) }
        }
        position += 1
        guard let argument = parenthesized() else { return nil }
        switch (function, index) {
        case (.root, let index?): return .binary(.root, index, argument)
        case (.log, let base?): return .binary(.log, base, argument)
        case (.root, nil): return nil
        default: return .call(function, argument)
        }
    }

    private mutating func parenthesized() -> Expression? {
        guard let inner = nested({ $0.bitOr() }), next == .rightParen else { return nil }
        position += 1
        return inner
    }

    /// The units at `index` and the index past them. `in` is the inch unless a conversion starts there.
    private func unit(at index: Int) -> ([CalcUnit], Int)? {
        switch token(at: index) {
        case .unit(let units):
            return (units, index + 1)
        case .keywordIn where !isConversion(at: index):
            return ([Units.inch], index + 1)
        case .squared, .cubed:
            let power = token(at: index) == .squared ? 2 : 3
            let length: [CalcUnit]? = switch token(at: index + 1) {
            case .unit(let units): units
            case .keywordIn: [Units.inch]
            default: nil
            }
            let raised = length?.compactMap { $0.raised(to: power) } ?? []
            return raised.isEmpty ? nil : (raised, index + 2)
        default:
            return nil
        }
    }

    private func target(at index: Int) -> (Target, Int)? {
        if case .format(let format) = token(at: index) { return (.format(format), index + 1) }
        if token(at: index) == .keywordIn { return (.units([Units.inch]), index + 1) }
        return unit(at: index).map { (.units($0), $1) }
    }

    /// `in` starts a conversion when a target follows it and ends the query, as in `5 ft 3 in in cm`.
    private func isConversion(at index: Int) -> Bool {
        guard let (_, end) = target(at: index + 1) else { return false }
        return end == tokens.count || ppiClause(at: end) != nil
    }

    private func ppiClause(at index: Int) -> Double? {
        guard index + 3 == tokens.count, token(at: index) == .at, case .number(let ppi) = token(at: index + 1),
              token(at: index + 2) == .ppi else { return nil }
        return ppi
    }

    /// Caps recursion so a pasted wall of "(" or "-" cannot overflow the stack.
    private mutating func nested(_ rule: (inout Parser) -> Expression?) -> Expression? {
        guard depth < 64 else { return nil }
        depth += 1
        defer { depth -= 1 }
        return rule(&self)
    }
}

/// Percent sentences, each read to the end of the query:
/// `5% on 30`, `6% off 40`, `15% tip on 80`         the result
/// `5% of what is 6`, `10 is 20% of what`        the base
/// `50 as a % of 100`, `10 is what % of 50`       the rate
extension Parser {
    fileprivate mutating func percentSentence() -> Expression? {
        guard PercentRelation.mayStart(tokens), let lhs = additive() else { return nil }
        if case .percent = lhs { return sentence(rate: lhs) }
        switch (next, token(at: position + 1), token(at: position + 2)) {
        case (.convert, .percent, _), (.equals, .what, .percent):
            // `as a % of` is three tokens, `is what % of` four.
            position += next == .convert ? 2 : 3
            guard let relation = PercentRelation(next) else { return nil }
            position += 1
            return rest().map { relation.rate(result: lhs, base: $0) }
        case (.equals, _, _):
            position += 1
            guard let rate = postfix(), case .percent = rate, let relation = PercentRelation(next),
                  token(at: position + 1) == .what, position + 2 == tokens.count else { return nil }
            return relation.base(rate: rate, result: lhs)
        default:
            return nil
        }
    }

    /// `5% on 30` and `5% on what is 6`. `5% of 30` is already a product.
    private mutating func sentence(rate: Expression) -> Expression? {
        guard let relation = PercentRelation(next) else { return nil }
        guard token(at: position + 1) == .what else {
            guard relation != .part else { return nil }
            position += 1
            return rest().map { relation.result(rate: rate, base: $0) }
        }
        guard token(at: position + 2) == .equals else { return nil }
        position += 3
        return rest().map { relation.base(rate: rate, result: $0) }
    }

    /// The last part of a sentence, which must end the query.
    private mutating func rest() -> Expression? {
        guard let expression = additive(), position == tokens.count else { return nil }
        return expression
    }
}

extension Expression {
    /// The rightmost part of a chain of mixed quantities.
    fileprivate var lastQuantity: Expression {
        if case .binary(.add, _, let rhs) = self { return rhs }
        return self
    }

    /// The unit words written in the query, by their most likely unit: `100 ms + 50 ms` has one, `2h 30m` two.
    var writtenUnits: Set<String> {
        switch self {
        case .quantity(_, let units): units.first.map { [$0.symbol] } ?? []
        case .number, .literal: []
        case .negate(let operand), .percent(let operand), .factorial(let operand), .call(_, let operand),
             .convert(let operand, _): operand.writtenUnits
        case .binary(_, let lhs, let rhs): lhs.writtenUnits.union(rhs.writtenUnits)
        }
    }

    /// The base of the leftmost `0b`, `0o`, or `0x` literal, in which the answer is written.
    var literalBase: NumberBase? {
        switch self {
        case .literal(_, let base): base
        case .number, .quantity: nil
        case .negate(let operand), .percent(let operand), .factorial(let operand), .call(_, let operand),
             .convert(let operand, _): operand.literalBase
        case .binary(_, let lhs, let rhs): lhs.literalBase ?? rhs.literalBase
        }
    }
}
