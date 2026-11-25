import Foundation

public struct FileResult: Equatable, Sendable {
    public let url: URL
    public let name: String
    /// The parent folder with `~` for the home folder, such as `~/Developer/lab/helm/docs`.
    public let parentPath: String
    public let lastUsed: Date?

    public init(url: URL, lastUsed: Date?, home: URL) {
        self.url = url
        self.lastUsed = lastUsed
        name = url.lastPathComponent
        let parent = url.deletingLastPathComponent().path
        let homePath = home.path
        if parent == homePath {
            parentPath = "~"
        } else if parent.hasPrefix(homePath + "/") {
            parentPath = "~" + parent.dropFirst(homePath.count)
        } else {
            parentPath = parent
        }
    }
}

public enum FileRanker {
    public static let recentLimit = 50

    public static func recent(_ results: [FileResult]) -> [FileResult] {
        Array(results.sorted { $0.lastUsed ?? .distantPast > $1.lastUsed ?? .distantPast }.prefix(recentLimit))
    }

    /// How closely a name matches the query, closest first. A typo match does not hold the query.
    enum Closeness: Comparable {
        case exact, exactWithExtension, startsWith, wordStartsWith, rest, typo(edits: Int)
    }

    private static let folding: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    /// A word starts at the start of the name, after a character that is no letter or digit, where a letter meets a
    /// digit, and at a capital that follows a small letter, as in `myPlan`. Spotlight's `w` flag splits names the
    /// same way.
    static func closeness(of name: String, to term: String) -> Closeness {
        if name.compare(term, options: folding) == .orderedSame { return .exact }
        if (name as NSString).deletingPathExtension.compare(term, options: folding) == .orderedSame {
            return .exactWithExtension
        }
        var rest = name.startIndex..<name.endIndex
        var holds = false
        while let match = name.range(of: term, options: folding, range: rest) {
            guard match.lowerBound > name.startIndex else { return .startsWith }
            let (before, first) = (name[name.index(before: match.lowerBound)], name[match.lowerBound])
            let startsWord = !before.isLetter && !before.isNumber || before.isLetter != first.isLetter
                || before.isLowercase && first.isUppercase
            if startsWord { return .wordStartsWith }
            holds = true
            rest = name.index(after: match.lowerBound)..<name.endIndex
        }
        guard !holds, let edits = TypoMatch.edits(of: name, to: term) else { return .rest }
        return .typo(edits: edits)
    }

    /// A name that is the query comes first, then a name that is the query plus an extension, shortest first; then
    /// names that start with the query, names with a word that starts with it, the rest, and last the typo matches,
    /// fewest edits first, then shortest first. Within each of these the fuzzy score orders the names, and ties go to
    /// the most recently used, then to the order of `results`. A name Spotlight matched but FuzzyMatch does not is
    /// kept, since Spotlight already chose it.
    public static func rank(_ results: [FileResult], query: String, matcher: Matcher = Matcher()) -> [FileResult] {
        let scores = matcher.scores(for: query, in: results.map(\.name))
        let term = query.trimmingCharacters(in: .whitespaces)
        let closeness = results.map { Self.closeness(of: $0.name, to: term) }
        return results.indices.sorted { lhs, rhs in
            if closeness[lhs] != closeness[rhs] { return closeness[lhs] < closeness[rhs] }
            let (left, right) = (results[lhs].name.count, results[rhs].name.count)
            if closeness[lhs] == .exactWithExtension || closeness[lhs] > .rest, left != right { return left < right }
            if scores[lhs] != scores[rhs] { return (scores[lhs] ?? -1) > (scores[rhs] ?? -1) }
            return results[lhs].lastUsed ?? .distantPast > results[rhs].lastUsed ?? .distantPast
        }.map { results[$0] }
    }
}

/// The rows of one file search. Its queries run at once and each hands over names as it finds them, so the closest
/// names do not arrive first and a file can arrive from several queries. Each file is listed once, and the rows are
/// always in `FileRanker.rank` order for the search text: rows that arrive later join that order, and rows that tie
/// stay in the order they arrived. Past `limit` rows the last ones go, so the closest names stay. A text with a `/`
/// ranks by its `FileNameQuery` name and lists only the files in its folder.
public struct FileMatches: Equatable, Sendable {
    public let text: String
    public let query: FileNameQuery
    public let limit: Int
    public private(set) var rows: [FileResult] = []
    private var urls: Set<URL> = []

    public init(text: String, limit: Int = .max) {
        self.text = text
        query = FileNameQuery(text)
        self.limit = limit
    }

    // shortcut: the folder filters the at most 200 names each query hands over, so a name held by more files than
    // that can miss the typed folder's file; list the folder's children too if that shows up.
    /// Adds the files not listed yet. Returns false when the rows stay as they are.
    public mutating func add(_ found: [FileResult]) -> Bool {
        let new = found.filter { query.holds($0) && urls.insert($0.url).inserted }
        guard !new.isEmpty else { return false }
        let ranked = Array(FileRanker.rank(rows + new, query: query.name).prefix(limit))
        guard ranked != rows else { return false }
        rows = ranked
        return true
    }
}
