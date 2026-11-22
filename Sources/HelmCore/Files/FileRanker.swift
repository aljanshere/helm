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

    /// A name that is the query, with or without its extension, comes first; then names that match by fuzzy score,
    /// then the rest; ties go to the most recently used, then to Spotlight's order. A name Spotlight matched but
    /// FuzzyMatch does not is kept, since Spotlight already chose it.
    public static func rank(_ results: [FileResult], query: String, matcher: Matcher = Matcher()) -> [FileResult] {
        let scores = matcher.scores(for: query, in: results.map(\.name))
        let term = query.trimmingCharacters(in: .whitespaces)
        let exact = results.map { result in
            [result.name, (result.name as NSString).deletingPathExtension].contains {
                $0.compare(term, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }
        }
        return results.indices.sorted { lhs, rhs in
            if exact[lhs] != exact[rhs] { return exact[lhs] }
            if scores[lhs] != scores[rhs] { return (scores[lhs] ?? -1) > (scores[rhs] ?? -1) }
            return results[lhs].lastUsed ?? .distantPast > results[rhs].lastUsed ?? .distantPast
        }.map { results[$0] }
    }
}
