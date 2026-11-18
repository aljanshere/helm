import Foundation

/// The `Use "<term>" with…` section of a typed query.
enum Fallbacks {
    /// Every enabled item that takes the query and is marked as a fallback, by fallback order, then title, leaving
    /// out what Results already shows. `items` holds only enabled items.
    static func section(
        term: String, items: [RootItem], preferences: [ItemID: ItemPreferences], results: [RootItem]
    ) -> ResultSection? {
        var orders: [ItemID: Double] = [:]
        for preferences in preferences.values where preferences.isEnabled {
            if let order = preferences.fallbackOrder { orders[preferences.item] = order }
        }
        for item in results { orders[item.id] = nil }
        guard !orders.isEmpty else { return nil }
        let rows = items.filter { orders[$0.id] != nil && $0.takesQuery }.sorted { lhs, rhs in
            let (left, right) = (orders[lhs.id] ?? 0, orders[rhs.id] ?? 0)
            return left != right ? left < right : lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
        guard !rows.isEmpty else { return nil }
        return ResultSection(kind: .fallback(term: term), title: "Use \"\(term)\" with…", rows: rows)
    }
}
