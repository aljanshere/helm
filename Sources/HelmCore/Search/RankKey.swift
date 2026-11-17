import Foundation

/// The order of a typed query's results. `a < b` means `a` ranks above `b`; the first field that differs decides.
public struct RankKey: Comparable, Sendable {
    public let exactAlias: Bool
    public let exactSearchTerm: Bool
    public let exactTitle: Bool
    public let aliasPrefix: Bool
    public let searchTermPrefix: Bool
    public let fuzzyScore: Int
    public let frecency: Double
    public let typePriority: Int
    public let collationKey: String

    public init(
        exactAlias: Bool = false,
        exactSearchTerm: Bool = false,
        exactTitle: Bool = false,
        aliasPrefix: Bool = false,
        searchTermPrefix: Bool = false,
        fuzzyScore: Int,
        frecency: Double,
        typePriority: Int,
        collationKey: String
    ) {
        self.exactAlias = exactAlias
        self.exactSearchTerm = exactSearchTerm
        self.exactTitle = exactTitle
        self.aliasPrefix = aliasPrefix
        self.searchTermPrefix = searchTermPrefix
        self.fuzzyScore = fuzzyScore
        self.frecency = frecency
        self.typePriority = typePriority
        self.collationKey = collationKey
    }

    public static func < (lhs: RankKey, rhs: RankKey) -> Bool {
        if lhs.exactAlias != rhs.exactAlias { return lhs.exactAlias }
        if lhs.exactSearchTerm != rhs.exactSearchTerm { return lhs.exactSearchTerm }
        if lhs.exactTitle != rhs.exactTitle { return lhs.exactTitle }
        if lhs.aliasPrefix != rhs.aliasPrefix { return lhs.aliasPrefix }
        if lhs.searchTermPrefix != rhs.searchTermPrefix { return lhs.searchTermPrefix }
        if lhs.fuzzyScore != rhs.fuzzyScore { return lhs.fuzzyScore > rhs.fuzzyScore }
        if lhs.frecency != rhs.frecency { return lhs.frecency > rhs.frecency }
        if lhs.typePriority != rhs.typePriority { return lhs.typePriority > rhs.typePriority }
        return lhs.collationKey.localizedStandardCompare(rhs.collationKey) == .orderedAscending
    }
}
