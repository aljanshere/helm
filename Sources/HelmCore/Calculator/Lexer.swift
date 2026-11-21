import Foundation

enum Token: Hashable, Sendable {
    case number(Double)
    /// `0b1010`, `0o17`, `0xff`: a result built from them is written in the first literal's base.
    case literal(Double, NumberBase)
    /// `@2x`.
    case density(Double)
    /// `pi` and `e`. Kept apart from numbers so `2pi` multiplies while `2 3` stays an error.
    case constant(Double)
    case plus, minus, times, divide, power, percent, modulo, leftParen, rightParen, percentOf, factorial
    case bitAnd, bitOr, bitXor, shiftLeft, shiftRight
    /// `at`: a data size at a data rate (`2 GB at 50 Mbps`), or the screen density in `at 326 ppi`.
    case at
    /// `to` and `as`. `in` is its own token, because it is also the inch.
    case convert, keywordIn
    /// `sq`/`square` and `cu`/`cubic` before a length.
    case squared, cubed
    case ppi
    /// The words of a percent sentence: `5% on 30`, `6% off 40`, `10 is what % of 50`. `equals` is `is`.
    case percentOn, percentOff, what, equals
    /// The `ways` that ends `120 split 3 ways`.
    case ways
    /// Every unit the word can name, most likely first.
    case unit([CalcUnit])
    case format(NumberFormat)
    case function(MathFunction)
}

enum MathFunction: Hashable, Sendable {
    case sqrt, cbrt, abs, round, floor, ceil, sin, cos, tan, asin, acos, atan, sinh, cosh, tanh, log, naturalLog,
         factorial
    /// `root 3 (27)` and `log 2 (8)` take their index or base before the parenthesis.
    case root
}

enum Lexer {
    static func tokens(_ query: String) -> [Token]? {
        let bytes = Array(normalized(query).utf8)
        var tokens: [Token] = []
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == space || byte == tab {
                index += 1
            } else if let (token, length) = symbol(bytes, at: index) {
                tokens.append(token)
                index += length
            } else if isDigit(byte) || byte == dot {
                guard let number = number(bytes, at: &index) else { return nil }
                tokens.append(number)
            } else if isLetter(byte) {
                guard let token = word(bytes, at: &index) else { return nil }
                tokens.append(token)
            } else {
                return nil
            }
        }
        return tokens
    }

    /// `1e-20` is scientific notation, while `3e` with no exponent digits stays 3 × e.
    static func exponentEnd(_ bytes: [UInt8], from index: Int) -> Int {
        guard index < bytes.count, bytes[index] | 0x20 == UInt8(ascii: "e") else { return index }
        var end = index + 1
        if end < bytes.count, bytes[end] == UInt8(ascii: "+") || bytes[end] == UInt8(ascii: "-") { end += 1 }
        guard end < bytes.count, isDigit(bytes[end]) else { return index }
        while end < bytes.count, isDigit(bytes[end]) { end += 1 }
        return end
    }

    /// Spells the few non-ASCII signs a calculation uses in ASCII, so the byte scanner never meets them.
    private static func normalized(_ query: String) -> String {
        guard query.utf8.contains(where: { $0 >= 0x80 }) else { return query }
        return query.replacingOccurrences(of: "°C", with: " c").replacingOccurrences(of: "°F", with: " f")
            .replacingOccurrences(of: "°", with: " deg").replacingOccurrences(of: "µ", with: "u")
            .replacingOccurrences(of: "μ", with: "u").replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
    }

    private static func symbol(_ bytes: [UInt8], at index: Int) -> (Token, Int)? {
        let next = index + 1 < bytes.count ? bytes[index + 1] : 0
        switch (bytes[index], next) {
        case (UInt8(ascii: "<"), UInt8(ascii: "<")): return (.shiftLeft, 2)
        case (UInt8(ascii: ">"), UInt8(ascii: ">")): return (.shiftRight, 2)
        case (UInt8(ascii: "@"), _): return density(bytes, at: index)
        default: return symbols[bytes[index]].map { ($0, 1) }
        }
    }

    private static func number(_ bytes: [UInt8], at index: inout Int) -> Token? {
        if let literal = baseLiteral(bytes, at: &index) { return literal }
        let start = index
        while index < bytes.count, isDigit(bytes[index]) || bytes[index] == dot { index += 1 }
        index = exponentEnd(bytes, from: index)
        guard let text = String(bytes: bytes[start..<index], encoding: .ascii) else { return nil }
        return Double(text).map(Token.number)
    }

    /// `0b1010`, `0o17`, and `0xff`. A literal running into more letters, such as `0xfg`, is no number.
    private static func baseLiteral(_ bytes: [UInt8], at index: inout Int) -> Token? {
        guard bytes[index] == UInt8(ascii: "0"), index + 2 < bytes.count,
              let (base, radix) = radixes[bytes[index + 1] | 0x20], digit(bytes[index + 2], radix: radix) != nil
        else {
            return nil
        }
        var end = index + 2
        var value: Double = 0
        while end < bytes.count, let digit = digit(bytes[end], radix: radix) {
            value = value * Double(radix) + Double(digit)
            end += 1
        }
        guard end == bytes.count || !isLetter(bytes[end]) && !isDigit(bytes[end]) else { return nil }
        index = end
        return .literal(value, base)
    }

    /// `@2x` and `@3x`: a screen density multiplier.
    private static func density(_ bytes: [UInt8], at index: Int) -> (Token, Int)? {
        var end = index + 1
        while end < bytes.count, isDigit(bytes[end]) { end += 1 }
        guard end > index + 1, end < bytes.count, bytes[end] | 0x20 == UInt8(ascii: "x"),
              end + 1 == bytes.count || !isLetter(bytes[end + 1]) && !isDigit(bytes[end + 1]),
              let text = String(bytes: bytes[index + 1..<end], encoding: .ascii), let factor = Double(text)
        else { return nil }
        return (.density(factor), end + 1 - index)
    }

    private static func digit(_ byte: UInt8, radix: Int) -> Int? {
        let value: Int
        if isDigit(byte) {
            value = Int(byte) - 48
        } else if (97...102).contains(byte | 0x20) {
            value = Int(byte | 0x20) - 87
        } else {
            return nil
        }
        return value < radix ? value : nil
    }

    private static func word(_ bytes: [UInt8], at index: inout Int) -> Token? {
        let end = letters(bytes, from: index)
        let text = ascii(bytes, index, end)
        if let (phrase, phraseEnd) = phrase(text, bytes, after: end) {
            index = phraseEnd
            return phrase
        }
        // `km/h` and `MB/s` are one unit, while `km/2` divides.
        if end + 1 < bytes.count, bytes[end] == UInt8(ascii: "/"), isLetter(bytes[end + 1]) {
            let denominatorEnd = letters(bytes, from: end + 1)
            let compound = text + "/" + ascii(bytes, end + 1, denominatorEnd)
            if let units = Units.named(compound) {
                index = denominatorEnd
                return .unit(units)
            }
        }
        // `m2` and `ft3` are a square meter and a cubic foot.
        if end < bytes.count, bytes[end] == UInt8(ascii: "2") || bytes[end] == UInt8(ascii: "3"),
           end + 1 == bytes.count || !isDigit(bytes[end + 1]) && bytes[end + 1] != dot,
           let raised = Units.named(text)?.first?.raised(to: Int(bytes[end]) - 48) {
            index = end + 1
            return .unit([raised])
        }
        index = end
        if let token = words[text.lowercased()] { return token }
        if let format = Units.formats[text.lowercased()] { return .format(format) }
        if let units = Units.named(text) { return .unit(units) }
        return nil
    }

    /// Two-word names: `divided by`, `nautical miles`, `fl oz`.
    private static func phrase(_ first: String, _ bytes: [UInt8], after end: Int) -> (Token, Int)? {
        guard let seconds = phrases[first.lowercased()] else { return nil }
        var start = end
        while start < bytes.count, bytes[start] == space { start += 1 }
        guard start > end, start < bytes.count, isLetter(bytes[start]) else { return nil }
        let secondEnd = letters(bytes, from: start)
        guard let token = seconds[ascii(bytes, start, secondEnd).lowercased()] else { return nil }
        return (token, secondEnd)
    }

    private static func letters(_ bytes: [UInt8], from start: Int) -> Int {
        var end = start
        while end < bytes.count, isLetter(bytes[end]) { end += 1 }
        return end
    }

    private static func ascii(_ bytes: [UInt8], _ start: Int, _ end: Int) -> String {
        String(bytes: bytes[start..<end], encoding: .ascii) ?? ""
    }

    private static let space = UInt8(ascii: " ")
    private static let tab = UInt8(ascii: "\t")
    private static let dot = UInt8(ascii: ".")
    private static let radixes: [UInt8: (NumberBase, Int)] = [
        UInt8(ascii: "b"): (.binary, 2), UInt8(ascii: "o"): (.octal, 8), UInt8(ascii: "x"): (.hexadecimal, 16)
    ]

    private static let symbols: [UInt8: Token] = [
        UInt8(ascii: "+"): .plus, UInt8(ascii: "-"): .minus, UInt8(ascii: "*"): .times, UInt8(ascii: "/"): .divide,
        UInt8(ascii: "^"): .power, UInt8(ascii: "%"): .percent, UInt8(ascii: "("): .leftParen,
        UInt8(ascii: ")"): .rightParen, UInt8(ascii: "!"): .factorial, UInt8(ascii: "&"): .bitAnd,
        UInt8(ascii: "|"): .bitOr
    ]

    private static let words: [String: Token] = [
        "x": .times, "times": .times, "mul": .times, "plus": .plus, "minus": .minus, "divide": .divide,
        "with": .plus, "without": .minus, "subtract": .minus,
        "of": .percentOf, "mod": .modulo, "and": .plus, "xor": .bitXor, "at": .at,
        "to": .convert, "as": .convert, "into": .convert, "in": .keywordIn,
        "percent": .percent, "on": .percentOn, "off": .percentOff, "what": .what, "is": .equals,
        "split": .divide, "ways": .ways,
        "sq": .squared, "square": .squared, "cu": .cubed, "cubic": .cubed, "cb": .cubed, "ppi": .ppi, "dpi": .ppi,
        "pi": .constant(.pi), "e": .constant(M_E),
        "sqrt": .function(.sqrt), "cbrt": .function(.cbrt), "root": .function(.root), "abs": .function(.abs),
        "round": .function(.round), "floor": .function(.floor), "ceil": .function(.ceil),
        "sin": .function(.sin), "cos": .function(.cos), "tan": .function(.tan),
        "asin": .function(.asin), "acos": .function(.acos), "atan": .function(.atan),
        "arcsin": .function(.asin), "arccos": .function(.acos), "arctan": .function(.atan),
        "sinh": .function(.sinh), "cosh": .function(.cosh), "tanh": .function(.tanh),
        "log": .function(.log), "ln": .function(.naturalLog), "fact": .function(.factorial),
        "factorial": .function(.factorial)
    ]

    private static let phrases: [String: [String: Token]] = {
        let nautical = Units.named("nmi").map(Token.unit)!
        let fluidOunce = Units.named("floz").map(Token.unit)!
        return [
            "divided": ["by": .divide], "divide": ["by": .divide], "multiplied": ["by": .times],
            "as": ["a": .convert], "tip": ["on": .percentOn], "split": ["between": .divide, "by": .divide],
            "nautical": ["mile": nautical, "miles": nautical], "fl": ["oz": fluidOunce],
            "fluid": ["ounce": fluidOunce, "ounces": fluidOunce]
        ]
    }()

    private static func isDigit(_ byte: UInt8) -> Bool { byte >= 48 && byte <= 57 }
    private static func isLetter(_ byte: UInt8) -> Bool { (byte | 0x20) >= 97 && (byte | 0x20) <= 122 }
}
