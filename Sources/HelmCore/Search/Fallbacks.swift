import Foundation

/// The `Use "<term>" with…` section of a typed query.
public enum Fallbacks {
    /// Every enabled item that takes the query and is marked as a fallback, by fallback order, then title.
    public static func ordered(items: [RootItem], preferences: [ItemID: ItemPreferences]) -> [RootItem] {
        var orders: [ItemID: Double] = [:]
        for preferences in preferences.values where preferences.isEnabled {
            if let order = preferences.fallbackOrder { orders[preferences.item] = order }
        }
        guard !orders.isEmpty else { return [] }
        return items.filter { orders[$0.id] != nil && $0.takesQuery }.sorted { lhs, rhs in
            let (left, right) = (orders[lhs.id] ?? 0, orders[rhs.id] ?? 0)
            return left != right ? left < right : lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    /// The fallbacks, leaving out what Results already shows.
    static func section(
        term: String, items: [RootItem], preferences: [ItemID: ItemPreferences], results: [RootItem]
    ) -> ResultSection? {
        let fallbacks = ordered(items: items, preferences: preferences)
        guard !fallbacks.isEmpty else { return nil }
        let shown = Set(results.map(\.id))
        let rows = fallbacks.filter { !shown.contains($0.id) }
        guard !rows.isEmpty else { return nil }
        return ResultSection(kind: .fallback(term: term), title: "Use \"\(term)\" with…", rows: rows)
    }
}
