/// How a rate ties a base to a result: `5% of 30` is the part 1.5, `5% on 30` adds it (31.5), and `5% off 30`
/// removes it (28.5). A sentence knows two of the three and asks for the third with `what`.
enum PercentRelation {
    case part, added, removed

    init?(_ token: Token?) {
        switch token {
        case .percentOf: self = .part
        case .percentOn: self = .added
        case .percentOff: self = .removed
        default: return nil
        }
    }

    /// The result: `5% on 30`.
    func result(rate: Expression, base: Expression) -> Expression {
        switch self {
        case .part: .binary(.multiply, rate, base)
        case .added: .binary(.add, base, rate)
        case .removed: .binary(.subtract, base, rate)
        }
    }

    /// The base: `5% on what is 6`.
    func base(rate: Expression, result: Expression) -> Expression {
        switch self {
        case .part: .binary(.divide, result, rate)
        case .added: .binary(.divide, result, .binary(.add, .number(1), rate))
        case .removed: .binary(.divide, result, .binary(.subtract, .number(1), rate))
        }
    }

    /// The rate, written as a percent: `70 as a % on 20` is 250%.
    func rate(result: Expression, base: Expression) -> Expression {
        let ratio: Expression = switch self {
        case .part: .binary(.divide, result, base)
        case .added: .binary(.divide, .binary(.subtract, result, base), base)
        case .removed: .binary(.divide, .binary(.subtract, base, result), base)
        }
        return .convert(ratio, .format(.percent))
    }

    /// Whether the tokens hold a word that only a percent sentence uses, so other queries parse once.
    static func mayStart(_ tokens: [Token]) -> Bool {
        var previous: Token?
        for token in tokens {
            switch token {
            case .percentOn, .percentOff, .what, .equals: return true
            case .percent where previous == .convert: return true
            default: previous = token
            }
        }
        return false
    }
}
