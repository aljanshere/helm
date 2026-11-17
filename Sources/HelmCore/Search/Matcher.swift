import FuzzyMatch
import Foundation

public enum MatchField: Sendable {
    case title, subtitle, keyword, bundleID
}

public struct Match: Equatable, Sendable {
    public let field: MatchField
    /// FuzzyMatch's 0 to 1 score, times 1000.
    public let score: Int
}

/// The only file that knows FuzzyMatch, so swapping the library touches nothing else.
public struct Matcher: Sendable {
    public enum Mode: String, CaseIterable, Sendable {
        case editDistance, smithWaterman
    }

    /// The mode with more passes in `MatcherFixtureTests`: Smith-Waterman 55 of 55, edit distance 51 of 55.
    public static let defaultMode = Mode.smithWaterman
    /// Every fixture pair holds from 0.45 to 0.65. Below 0.45 one letter also matches mid-word (Safari for `a`),
    /// which the target app's high sensitivity rejects; 0.5 keeps a margin on both sides.
    static let minScore = 0.5

    private let fuzzy: FuzzyMatcher

    public init(mode: Mode = defaultMode) {
        let wordStart = SmithWatermanConfig.default.bonusBoundaryWhitespace
        let algorithm: MatchingAlgorithm = switch mode {
        case .editDistance: .editDistance()
        // the target app treats a camelCase hump (the E in TextEdit) as a word start like the letter after a space.
        case .smithWaterman: .smithWaterman(SmithWatermanConfig(bonusCamelCase: wordStart))
        }
        fuzzy = FuzzyMatcher(config: MatchConfig(minScore: Self.minScore, algorithm: algorithm))
    }

    /// Lowercased, NFC, with leading spaces trimmed.
    public static func normalize(_ query: String) -> String {
        String(query.drop { $0 == " " }).lowercased().precomposedStringWithCanonicalMapping
    }

    /// Diacritics folded, as the target app transliterates, so `şəkil` finds Şəkil and `cay` finds Çay. FuzzyMatch folds
    /// case only for ASCII and Latin-1 and reads camelCase humps from ASCII capitals, so only other letters lowercase.
    static func fold(_ text: String) -> String {
        String(text.folding(options: .diacriticInsensitive, locale: nil).map { character in
            character.isASCII ? character : Character(character.lowercased())
        })
    }

    /// The best field match of each item that matches `query`, in the order of `items`.
    public func matches(for query: String, in items: [RootItem]) -> [(item: RootItem, match: Match)] {
        // the target app lets a typed space match nothing, so a space after a full title keeps that title.
        let text = Self.fold(Self.normalize(query)).trimmingCharacters(in: .whitespaces)
        guard let firstLetter = text.first.map(String.init) else { return [] }
        let prepared = fuzzy.prepare(text)
        let triesBundleID = text.contains(".")
        var buffer = fuzzy.makeBuffer()
        return items.compactMap { item in
            var fields = item.searchFields
            if triesBundleID, let bundleID = item.searchBundleID { fields.append((.bundleID, bundleID)) }
            var best: Match?
            for (field, candidate) in fields {
                guard let scored = fuzzy.score(candidate, against: prepared, buffer: &buffer) else { continue }
                var score = Int((scored.score * 1000).rounded())
                // the target app scores a match that starts at index 0 above one at a later word start; FuzzyMatch ties them.
                if candidate.first?.lowercased() == firstLetter,
                   fuzzy.highlight(candidate, against: prepared)?.first?.lowerBound == candidate.startIndex {
                    score += 1
                }
                if score > best?.score ?? -1 { best = Match(field: field, score: score) }
            }
            return best.map { (item, $0) }
        }
    }
}
