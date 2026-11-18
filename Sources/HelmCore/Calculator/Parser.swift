indirect enum Expression: Equatable, Sendable {
    case number(Double)
    case negate(Expression)
    case percent(Expression)
    case binary(BinaryOperator, Expression, Expression)
    case call(MathFunction, Expression)
}

enum BinaryOperator: Sendable {
    case add, subtract, multiply, divide, power
}

/// additive       := multiplicative (("+" | "-") multiplicative)*
/// multiplicative := unary (("*" | "x" | "/") unary | "of" unary)*   "of" only after a percent
/// unary          := "-" unary | postfix
/// postfix        := power "%"?
/// power          := primary ("^" unary)?
/// primary        := number | "(" additive ")" | function "(" additive ")"
struct Parser {
    private let tokens: [Token]
    private var position = 0
    private var depth = 0

    static func parse(_ tokens: [Token]) -> Expression? {
        var parser = Parser(tokens: tokens)
        guard let expression = parser.additive(), parser.position == tokens.count else { return nil }
        return expression
    }

    private init(tokens: [Token]) { self.tokens = tokens }

    private var next: Token? { position < tokens.count ? tokens[position] : nil }

    private mutating func additive() -> Expression? {
        guard var lhs = multiplicative() else { return nil }
        while let token = next, token == .plus || token == .minus {
            position += 1
            guard let rhs = multiplicative() else { return nil }
            lhs = .binary(token == .plus ? .add : .subtract, lhs, rhs)
        }
        return lhs
    }

    private mutating func multiplicative() -> Expression? {
        guard var lhs = unary() else { return nil }
        while let token = next {
            let operation: BinaryOperator
            switch token {
            case .times: operation = .multiply
            case .divide: operation = .divide
            case .percentOf:
                guard case .percent = lhs else { return nil }
                operation = .multiply
            default: return lhs
            }
            position += 1
            guard let rhs = unary() else { return nil }
            lhs = .binary(operation, lhs, rhs)
        }
        return lhs
    }

    private mutating func unary() -> Expression? {
        guard next == .minus else { return postfix() }
        position += 1
        return nested { $0.unary() }.map(Expression.negate)
    }

    private mutating func postfix() -> Expression? {
        guard let base = power() else { return nil }
        guard next == .percent else { return base }
        position += 1
        return .percent(base)
    }

    private mutating func power() -> Expression? {
        guard let base = primary() else { return nil }
        guard next == .power else { return base }
        position += 1
        return nested { $0.unary() }.map { .binary(.power, base, $0) }
    }

    private mutating func primary() -> Expression? {
        switch next {
        case .number(let value):
            position += 1
            return .number(value)
        case .leftParen:
            position += 1
            return parenthesized()
        case .function(let function):
            position += 1
            guard next == .leftParen else { return nil }
            position += 1
            return parenthesized().map { .call(function, $0) }
        default:
            return nil
        }
    }

    private mutating func parenthesized() -> Expression? {
        guard let inner = nested({ $0.additive() }), next == .rightParen else { return nil }
        position += 1
        return inner
    }

    /// Caps recursion so a pasted wall of "(" or "-" cannot overflow the stack.
    private mutating func nested(_ rule: (inout Parser) -> Expression?) -> Expression? {
        guard depth < 64 else { return nil }
        depth += 1
        defer { depth -= 1 }
        return rule(&self)
    }
}
