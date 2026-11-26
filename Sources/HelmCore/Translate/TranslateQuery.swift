import Foundation

/// A language a Translate card names, by its BCP 47 identifier, such as `en` or `zh-Hant`.
public struct TranslationLanguage: Hashable, Sendable {
    public let code: String
    /// The English name, such as "Azerbaijani".
    public let name: String

    public static let azerbaijani = TranslationLanguage(code: "az")

    private static let english = Locale(identifier: "en_US")

    public init(code: String) {
        self.code = code
        let base = String(code.prefix { $0 != "-" })
        name = Self.english.localizedString(forLanguageCode: base) ?? code
    }

    /// The language without its script or region, so `zh-Hant` and `zh` are one language.
    public var base: String { String(code.prefix { $0 != "-" }) }

    /// Every ISO 639-1 language with an English name, shortest name first, so a typed prefix picks "Malay" over
    /// "Malayalam".
    private static let all: [(language: TranslationLanguage, folded: String)] = Locale.LanguageCode.isoLanguageCodes
        .map(\.identifier).filter { $0.count == 2 }.map(TranslationLanguage.init(code:))
        .filter { $0.name != $0.code }
        .map { (language: $0, folded: fold($0.name)) }
        .sorted { $0.folded.count != $1.folded.count ? $0.folded.count < $1.folded.count : $0.folded < $1.folded }

    /// At least 3 typed characters: the whole English name, a prefix of it, or, from 5 characters, the name with one
    /// typo. A code such as `de` never matches, so short words in a search do not start a translation.
    public static func named(_ typed: String) -> TranslationLanguage? {
        let text = fold(typed)
        guard text.count >= 3 else { return nil }
        if let exact = all.first(where: { $0.folded == text }) { return exact.language }
        if let prefix = all.first(where: { $0.folded.hasPrefix(text) }) { return prefix.language }
        guard text.count >= 5 else { return nil }
        return all.first { editDistance(text, $0.folded) <= 1 }?.language
    }

    private static func fold(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces).lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
    }

    /// The optimal string alignment distance, so a swapped pair of letters counts as one typo.
    static func editDistance(_ lhs: String, _ rhs: String) -> Int {
        let lhs = Array(lhs), rhs = Array(rhs)
        guard !lhs.isEmpty, !rhs.isEmpty else { return max(lhs.count, rhs.count) }
        var rows = [[Int]](repeating: [Int](repeating: 0, count: rhs.count + 1), count: lhs.count + 1)
        for row in 0...lhs.count { rows[row][0] = row }
        for column in 0...rhs.count { rows[0][column] = column }
        for row in 1...lhs.count {
            for column in 1...rhs.count {
                let cost = lhs[row - 1] == rhs[column - 1] ? 0 : 1
                var best = min(rows[row - 1][column] + 1, rows[row][column - 1] + 1, rows[row - 1][column - 1] + cost)
                if row > 1, column > 1, lhs[row - 1] == rhs[column - 2], lhs[row - 2] == rhs[column - 1] {
                    best = min(best, rows[row - 2][column - 2] + 1)
                }
                rows[row][column] = best
            }
        }
        return rows[lhs.count][rhs.count]
    }
}

/// A root search query of the form `<text> in <language>` or `<text> into <language>`.
public struct TranslateQuery: Hashable, Sendable {
    public let text: String
    public let target: TranslationLanguage

    public init(text: String, target: TranslationLanguage) {
        self.text = text
        self.target = target
    }

    /// The last ` in ` or ` into ` whose rest names a language splits the query, so `log in in english` translates
    /// "log in".
    public init?(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let separators = [" in ", " into "].flatMap { separator in
            trimmed.ranges(of: separator, options: .caseInsensitive)
        }.sorted { $0.lowerBound > $1.lowerBound }
        for separator in separators {
            let text = trimmed[..<separator.lowerBound].trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty, let target = TranslationLanguage.named(String(trimmed[separator.upperBound...])) else {
                continue
            }
            self.init(text: text, target: target)
            return
        }
        return nil
    }
}

private extension String {
    func ranges(of separator: String, options: String.CompareOptions) -> [Range<Index>] {
        var found: [Range<Index>] = []
        var start = startIndex
        while let range = range(of: separator, options: options, range: start..<endIndex) {
            found.append(range)
            start = index(after: range.lowerBound)
        }
        return found
    }
}
