import Foundation

public struct FrecencyRecord: Equatable, Sendable {
    public let item: ItemID
    public var frecencyDate: Double
    public var searchTerms: [String]
    public var openedAt: Date

    public init(item: ItemID, frecencyDate: Double, searchTerms: [String], openedAt: Date) {
        self.item = item
        self.frecencyDate = frecencyDate
        self.searchTerms = searchTerms
        self.openedAt = openedAt
    }
}

public enum SearchTermMatch: Sendable {
    case exact, prefix
}

extension FrecencyRecord {
    static let halfLife: TimeInterval = 864_000
    static let termLifetime: TimeInterval = 17 * 86_400
    static let termLimit = 3
    static let visitBoost = 100.0

    public func score(at now: Date) -> Double {
        max(1, pow(2, (frecencyDate - now.timeIntervalSince1970) / Self.halfLife))
    }

    public static func visit(_ record: FrecencyRecord?, item: ItemID, term: String, at now: Date) -> FrecencyRecord {
        let seconds = now.timeIntervalSince1970
        let decayed = record?.score(at: now) ?? 1
        let normalized = Matcher.normalize(term)
        var terms = (record?.searchTerms ?? []).filter { $0 != normalized }
        if !normalized.isEmpty { terms.append(normalized) }
        return FrecencyRecord(
            item: item,
            frecencyDate: seconds + halfLife * log2(decayed + visitBoost),
            searchTerms: Array(terms.suffix(termLimit)),
            openedAt: now
        )
    }

    public func searchTermMatch(_ query: String, at now: Date) -> SearchTermMatch? {
        let query = Matcher.normalize(query)
        guard !query.isEmpty, score(at: now) > 1, now.timeIntervalSince(openedAt) < Self.termLifetime else {
            return nil
        }
        if searchTerms.contains(query) { return .exact }
        let isPrefix = searchTerms.contains { term in
            term.hasPrefix(query) || (query.hasPrefix(term) && query.count - term.count <= 3)
        }
        return isPrefix ? .prefix : nil
    }
}
