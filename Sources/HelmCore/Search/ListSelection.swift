/// The selected row of a result list. It follows the top row until the user moves it, so rows that arrive late
/// never leave ↵ on a weaker row. After the user moves it, it stays on the user's row while that row is listed.
public struct ListSelection: Equatable, Sendable {
    /// The row the user moved to, or a row the list kept on purpose. Nil while the selection follows the top row.
    public private(set) var picked: ItemID?

    public init() {}

    /// Selects `kept` when it is listed, else the top row. Pass `picked` as `kept` when the rows change under the
    /// same search, and nil for a new search.
    public mutating func show(_ rows: [ItemID], keeping kept: ItemID?) -> ItemID? {
        picked = kept.flatMap { rows.contains($0) ? $0 : nil }
        return picked ?? rows.first
    }

    public mutating func userMoved(to row: ItemID?) {
        picked = row
    }
}
