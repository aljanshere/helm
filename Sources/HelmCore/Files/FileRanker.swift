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

    /// A name that is the query comes first, then a name that is the query plus an extension, shortest first; then
    /// names that match by fuzzy score, then the rest; ties go to the most recently used, then to Spotlight's order.
    /// A name Spotlight matched but FuzzyMatch does not is kept, since Spotlight already chose it.
    public static func rank(_ results: [FileResult], query: String, matcher: Matcher = Matcher()) -> [FileResult] {
        let scores = matcher.scores(for: query, in: results.map(\.name))
        let term = query.trimmingCharacters(in: .whitespaces)
        let isTerm = { (name: String) in
            name.compare(term, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        let exactness = results.map { result in
            isTerm(result.name) ? 2 : isTerm((result.name as NSString).deletingPathExtension) ? 1 : 0
        }
        return results.indices.sorted { lhs, rhs in
            if exactness[lhs] != exactness[rhs] { return exactness[lhs] > exactness[rhs] }
            let (left, right) = (results[lhs].name.count, results[rhs].name.count)
            if exactness[lhs] == 1, left != right { return left < right }
            if scores[lhs] != scores[rhs] { return (scores[lhs] ?? -1) > (scores[rhs] ?? -1) }
            return results[lhs].lastUsed ?? .distantPast > results[rhs].lastUsed ?? .distantPast
        }.map { results[$0] }
    }
}
