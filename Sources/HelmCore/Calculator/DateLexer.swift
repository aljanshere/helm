/// The words of a time or date sentence: `3pm London in Baku`, `today + 3 weeks`, `fromunix(1700000000)`.
enum DateToken: Equatable, Sendable {
    /// Lowercased.
    case word(String)
    case number(Double)
    /// `10:30`.
    case clock(hour: Int, minute: Int)
    /// `2026-12-25`.
    case isoDate(year: Int, month: Int, day: Int)
    case plus, minus, leftParen, rightParen

    static func tokens(_ query: String) -> [DateToken]? {
        let bytes = Array(query.utf8)
        var tokens: [DateToken] = []
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == space || byte == comma {
                index += 1
            } else if let symbol = symbols[byte] {
                tokens.append(symbol)
                index += 1
            } else if isDigit(byte) {
                guard let token = numeric(bytes, at: &index) else { return nil }
                tokens.append(token)
            } else if isLetter(byte) {
                let start = index
                while index < bytes.count, isLetter(bytes[index]) { index += 1 }
                guard let word = String(bytes: bytes[start..<index], encoding: .ascii) else { return nil }
                tokens.append(.word(word.lowercased()))
            } else {
                return nil
            }
        }
        return tokens
    }

    /// Whether the query holds `dddd-dd-dd`.
    static func containsISODate(_ query: String) -> Bool {
        let bytes = Array(query.utf8)
        guard bytes.count >= 10, bytes.contains(dash) else { return false }
        let shape = Array("dddd-dd-dd".utf8)
        return (0...bytes.count - 10).contains { start in
            shape.indices.allSatisfy { offset in
                let byte = bytes[start + offset]
                return shape[offset] == dash ? byte == dash : isDigit(byte)
            }
        }
    }

    private static func numeric(_ bytes: [UInt8], at index: inout Int) -> DateToken? {
        let first = digits(bytes, from: index)
        if first.end < bytes.count, bytes[first.end] == colon {
            let minute = digits(bytes, from: first.end + 1)
            guard minute.end - first.end == 3, first.value < 24, minute.value < 60 else { return nil }
            index = minute.end
            return .clock(hour: first.value, minute: minute.value)
        }
        if first.end - index == 4, first.end < bytes.count, bytes[first.end] == dash {
            let month = digits(bytes, from: first.end + 1)
            guard month.end - first.end == 3, month.end < bytes.count, bytes[month.end] == dash else { return nil }
            let day = digits(bytes, from: month.end + 1)
            guard day.end - month.end == 3 else { return nil }
            index = day.end
            return .isoDate(year: first.value, month: month.value, day: day.value)
        }
        var end = first.end
        if end + 1 < bytes.count, bytes[end] == dot, isDigit(bytes[end + 1]) {
            end = digits(bytes, from: end + 1).end
        }
        guard let text = String(bytes: bytes[index..<end], encoding: .ascii), let value = Double(text) else {
            return nil
        }
        index = end
        return .number(value)
    }

    /// Caps the run at 12 digits so the value never overflows.
    private static func digits(_ bytes: [UInt8], from start: Int) -> (value: Int, end: Int) {
        var end = start
        var value = 0
        while end < bytes.count, isDigit(bytes[end]), end - start < 12 {
            value = value * 10 + Int(bytes[end] - 48)
            end += 1
        }
        return (value, end)
    }

    private static let space = UInt8(ascii: " ")
    private static let comma = UInt8(ascii: ",")
    private static let colon = UInt8(ascii: ":")
    private static let dash = UInt8(ascii: "-")
    private static let dot = UInt8(ascii: ".")
    private static let symbols: [UInt8: DateToken] = [
        UInt8(ascii: "+"): .plus, UInt8(ascii: "-"): .minus, UInt8(ascii: "("): .leftParen,
        UInt8(ascii: ")"): .rightParen
    ]

    private static func isDigit(_ byte: UInt8) -> Bool { byte >= 48 && byte <= 57 }
    private static func isLetter(_ byte: UInt8) -> Bool { (byte | 0x20) >= 97 && (byte | 0x20) <= 122 }
}

extension DateToken {
    /// Every sentence but `in 3 weeks` holds one of these, so unit and arithmetic queries skip the date forms.
    var isAnchor: Bool {
        switch self {
        case .clock, .isoDate: true
        case .word(let word): Self.anchors.contains(word) || DateCalculator.isMonth(word)
        default: false
        }
    }

    private static let anchors: Set = [
        "time", "now", "today", "tomorrow", "yesterday", "next", "last", "this", "unix", "fromunix", "date", "days",
        "workdays", "weekdays", "business", "working", "ago", "later", "christmas", "noon", "midnight", "am",
        "pm"
    ]

    var word: String? {
        guard case .word(let text) = self else { return nil }
        return text
    }
}
