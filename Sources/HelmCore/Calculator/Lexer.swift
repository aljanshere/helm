import Foundation

enum Token: Equatable, Sendable {
    case number(Double)
    /// `pi` and `e`. Kept apart from numbers so `2pi` multiplies while `2 3` stays an error.
    case constant(Double)
    case plus, minus, times, divide, power, percent, modulo, leftParen, rightParen, percentOf
    case function(MathFunction)
}

enum MathFunction: Sendable {
    case sqrt, abs, round, floor, ceil, sin, cos, tan, log, naturalLog
}

enum Lexer {
    static func tokens(_ text: String) -> [Token]? {
        let bytes = Array(text.utf8)
        var tokens: [Token] = []
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if let symbol = symbols[byte] {
                tokens.append(symbol)
                index += 1
            } else if byte == space || byte == tab {
                index += 1
            } else if isDigit(byte) || byte == dot {
                let start = index
                while index < bytes.count, isDigit(bytes[index]) || bytes[index] == dot { index += 1 }
                index = exponentEnd(bytes, from: index)
                guard let text = String(bytes: bytes[start..<index], encoding: .ascii), let value = Double(text) else {
                    return nil
                }
                // `0x10` is a hex literal, not 0 × 10. Hex is unsupported, so it is no calculation.
                if text == "0", index + 1 < bytes.count, bytes[index] | 0x20 == UInt8(ascii: "x"),
                   isHexDigit(bytes[index + 1]) {
                    return nil
                }
                tokens.append(.number(value))
            } else if isLetter(byte) {
                let start = index
                while index < bytes.count, isLetter(bytes[index]) { index += 1 }
                guard let text = String(bytes: bytes[start..<index], encoding: .ascii),
                      let word = words[text.lowercased()] else { return nil }
                tokens.append(word)
            } else {
                return nil
            }
        }
        return tokens
    }

    /// `1e-20` is scientific notation, while `3e` with no exponent digits stays 3 × e.
    private static func exponentEnd(_ bytes: [UInt8], from index: Int) -> Int {
        guard index < bytes.count, bytes[index] | 0x20 == UInt8(ascii: "e") else { return index }
        var end = index + 1
        if end < bytes.count, bytes[end] == UInt8(ascii: "+") || bytes[end] == UInt8(ascii: "-") { end += 1 }
        guard end < bytes.count, isDigit(bytes[end]) else { return index }
        while end < bytes.count, isDigit(bytes[end]) { end += 1 }
        return end
    }

    private static let space = UInt8(ascii: " ")
    private static let tab = UInt8(ascii: "\t")
    private static let dot = UInt8(ascii: ".")

    private static let symbols: [UInt8: Token] = [
        UInt8(ascii: "+"): .plus, UInt8(ascii: "-"): .minus, UInt8(ascii: "*"): .times, UInt8(ascii: "/"): .divide,
        UInt8(ascii: "^"): .power, UInt8(ascii: "%"): .percent, UInt8(ascii: "("): .leftParen,
        UInt8(ascii: ")"): .rightParen
    ]

    private static let words: [String: Token] = [
        "x": .times, "of": .percentOf, "mod": .modulo, "pi": .constant(.pi), "e": .constant(M_E),
        "sqrt": .function(.sqrt), "abs": .function(.abs), "round": .function(.round), "floor": .function(.floor),
        "ceil": .function(.ceil), "sin": .function(.sin), "cos": .function(.cos), "tan": .function(.tan),
        "log": .function(.log), "ln": .function(.naturalLog)
    ]

    private static func isDigit(_ byte: UInt8) -> Bool { byte >= 48 && byte <= 57 }
    private static func isLetter(_ byte: UInt8) -> Bool { (byte | 0x20) >= 97 && (byte | 0x20) <= 122 }
    private static func isHexDigit(_ byte: UInt8) -> Bool { isDigit(byte) || (97...102).contains(byte | 0x20) }
}
