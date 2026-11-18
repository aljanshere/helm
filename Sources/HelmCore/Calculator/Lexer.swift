import Foundation

enum Token: Equatable, Sendable {
    case number(Double)
    case plus, minus, times, divide, power, percent, leftParen, rightParen, percentOf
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
                guard let text = String(bytes: bytes[start..<index], encoding: .ascii), let value = Double(text) else {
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

    private static let space = UInt8(ascii: " ")
    private static let tab = UInt8(ascii: "\t")
    private static let dot = UInt8(ascii: ".")

    private static let symbols: [UInt8: Token] = [
        UInt8(ascii: "+"): .plus, UInt8(ascii: "-"): .minus, UInt8(ascii: "*"): .times, UInt8(ascii: "/"): .divide,
        UInt8(ascii: "^"): .power, UInt8(ascii: "%"): .percent, UInt8(ascii: "("): .leftParen,
        UInt8(ascii: ")"): .rightParen
    ]

    private static let words: [String: Token] = [
        "x": .times, "of": .percentOf, "pi": .number(.pi), "e": .number(M_E),
        "sqrt": .function(.sqrt), "abs": .function(.abs), "round": .function(.round), "floor": .function(.floor),
        "ceil": .function(.ceil), "sin": .function(.sin), "cos": .function(.cos), "tan": .function(.tan),
        "log": .function(.log), "ln": .function(.naturalLog)
    ]

    private static func isDigit(_ byte: UInt8) -> Bool { byte >= 48 && byte <= 57 }
    private static func isLetter(_ byte: UInt8) -> Bool { (byte | 0x20) >= 97 && (byte | 0x20) <= 122 }
}
