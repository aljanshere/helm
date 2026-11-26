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
        name = Self.scriptNames[code] ?? Self.english.localizedString(forLanguageCode: base) ?? code
    }

    /// The language without its script or region, so `zh-Hant` and `zh` are one language.
    public var base: String { String(code.prefix { $0 != "-" }) }

    /// The code Apple Translation and the speech voices know: they name Norwegian `nb`, not `no`.
    public var systemCode: String { base == "no" ? "nb" : code }

    private static let scriptNames = ["zh-Hant": "Traditional Chinese"]

    /// Every ISO 639-1 language with an English name, Filipino, Traditional Chinese, and Farsi for Persian, shortest
    /// name first, so a typed prefix picks "Malay" over "Malayalam".
    private static let all: [(language: TranslationLanguage, folded: String)] = {
        let codes = Locale.LanguageCode.isoLanguageCodes.map(\.identifier).filter { $0.count == 2 } + ["fil", "zh-Hant"]
        let named = codes.map(TranslationLanguage.init(code:)).filter { $0.name != $0.code }
        return (named.map { (language: $0, folded: fold($0.name)) } + [(TranslationLanguage(code: "fa"), "farsi")])
            .sorted { $0.folded.count != $1.folded.count ? $0.folded.count < $1.folded.count : $0.folded < $1.folded }
    }()

    /// English names of countries and regions, such as "Japan", which never name a language: "made in japan" is a
    /// search, not a translation.
    private static let places = Set(Locale.Region.isoRegions.compactMap {
        english.localizedString(forRegionCode: $0.identifier).map(fold)
    })

    /// Common English words that start a language's name, so "notes in ice" is not a half-typed "Icelandic".
    /// The prefixes of 3+ letters that `NLEmbedding.wordEmbedding(for: .english)` lists, places left out.
    private static let words: Set<String> = [
        "arm", "ban", "bang", "bash", "bel", "bulgar", "cat", "chi", "chin", "chine", "church", "corn", "far", "fin",
        "germ", "her", "here", "hind", "hung", "ice", "inter", "iris", "kin", "limb", "lit", "luxe", "mace", "malt",
        "man", "mar", "mars", "marsh", "marshal", "nor", "north", "pal", "per", "polis", "port", "pun", "run", "sang",
        "sans", "sin", "soma", "south", "southern", "spa", "span", "sun", "swat", "tam", "ton", "tong", "tradition",
        "traditional", "vend", "vie", "wall", "west", "western"
    ]

    /// The whole English name, or a prefix of 3+ letters of it that is not a word of its own, as while the name is
    /// still being typed. A code such as `de` or a place such as "Japan" never matches, so a search stays a search.
    public static func named(_ typed: String) -> TranslationLanguage? {
        let text = fold(typed)
        guard text.count >= 3, !places.contains(text) else { return nil }
        if let exact = all.first(where: { $0.folded == text }) { return exact.language }
        guard !words.contains(text) else { return nil }
        return all.first { $0.folded.hasPrefix(text) }?.language
    }

    private static func fold(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespaces).lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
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
