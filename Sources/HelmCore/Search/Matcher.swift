import FuzzyMatch
import Foundation

public enum MatchField: Sendable {
    case alias, title, subtitle, keyword, bundleID
}

public struct Match: Equatable, Sendable {
    public let field: MatchField
    public let score: Int
}

public struct Matcher: Sendable {
    public enum Mode: String, CaseIterable, Sendable {
        case editDistance, smithWaterman
    }

    public static let defaultMode = Mode.smithWaterman
    static let minScore = 0.5

    private let fuzzy: FuzzyMatcher

    public init(mode: Mode = defaultMode) {
        let wordStart = SmithWatermanConfig.default.bonusBoundaryWhitespace
        let algorithm: MatchingAlgorithm = switch mode {
        case .editDistance: .editDistance()
        case .smithWaterman: .smithWaterman(SmithWatermanConfig(bonusCamelCase: wordStart))
        }
        fuzzy = FuzzyMatcher(config: MatchConfig(minScore: Self.minScore, algorithm: algorithm))
    }

    public static func normalize(_ query: String) -> String {
        String(query.drop { $0 == " " }).lowercased().precomposedStringWithCanonicalMapping
    }

    /// FuzzyMatch reads camelCase humps only from ASCII capitals and lowercases only ASCII, Latin-1, Greek, and
    /// Cyrillic, so ASCII keeps its case and every other character lowercases here.
    static func fold(_ text: String) -> String {
        String(text.folding(options: .diacriticInsensitive, locale: nil).map { character in
            character.isASCII ? character : Character(character.lowercased())
        })
    }

    public func matches(for query: String, in items: [RootItem]) -> [(item: RootItem, match: Match)] {
        let text = Self.fold(Self.normalize(query)).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return [] }
        let prepared = fuzzy.prepare(text)
        let triesBundleID = text.contains(".")
        var buffer = fuzzy.makeBuffer()
        return items.compactMap { item in
            var fields = item.foldedFields
            if triesBundleID, let bundleID = item.foldedBundleID { fields.append((.bundleID, bundleID)) }
            var best: Match?
            for (field, candidate) in fields {
                guard let score = score(candidate, against: prepared, buffer: &buffer) else { continue }
                if score > best?.score ?? -1 { best = Match(field: field, score: score) }
            }
            return best.map { (item, $0) }
        }
    }

    public func scores(for query: String, in candidates: [String]) -> [Int?] {
        let text = Self.fold(Self.normalize(query)).trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return candidates.map { _ in nil } }
        let prepared = fuzzy.prepare(text)
        var buffer = fuzzy.makeBuffer()
        return candidates.map { score(Self.fold($0), against: prepared, buffer: &buffer) }
    }

    private func score(_ candidate: String, against prepared: FuzzyQuery, buffer: inout ScoringBuffer) -> Int? {
        guard let scored = fuzzy.score(candidate, against: prepared, buffer: &buffer) else { return nil }
        let score = Int((scored.score * 1000).rounded())
        // the target app scores a match that starts at index 0 above one at a later word start; FuzzyMatch ties them.
        guard candidate.first?.lowercased() == prepared.original.first?.lowercased(),
              fuzzy.highlight(candidate, against: prepared)?.first?.lowerBound == candidate.startIndex else {
            return score
        }
        return score + 1
    }
}
