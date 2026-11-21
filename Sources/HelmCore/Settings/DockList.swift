/// Edits of the dock's ordered item ids (docs/spec.md, Dock).
public enum DockList {
    /// 11 buttons with one magnified are 705 points wide, inside the 750-point launcher; the editor button is the 11th.
    public static let maximumCount = 10

    /// The first `maximumCount` saved ids that name a `known` item, each once, in order. An uninstalled app or a
    /// deleted command or quicklink drops out here, so it neither draws a button nor counts toward `maximumCount`.
    /// A saved app the scan had not found when the dock was filled can come back as an 11th item; it stays hidden,
    /// and the next edit saves the dock without it.
    public static func resolved(_ ids: [ItemID], known: Set<ItemID>) -> [ItemID] {
        var seen = Set<ItemID>()
        return Array(ids.filter { known.contains($0) && seen.insert($0).inserted }.prefix(maximumCount))
    }

    /// The list to save after an edit: the `edited` ids, then the saved ids no `known` item names yet. An app the first
    /// scan has not found, or one that comes back after a reinstall, keeps its place in the saved list this way.
    public static func saving(_ edited: [ItemID], over saved: [ItemID], known: Set<ItemID>) -> [ItemID] {
        var seen = Set(edited)
        return edited + saved.filter { !known.contains($0) && seen.insert($0).inserted }
    }

    /// Removes `id`, or adds it at the end. Nil when the dock is full.
    public static func toggling(_ id: ItemID, in ids: [ItemID]) -> [ItemID]? {
        if ids.contains(id) { return ids.filter { $0 != id } }
        return ids.count < maximumCount ? ids + [id] : nil
    }

    /// Moves `id` by `offset` places, stopping at either end. Unchanged when `id` is not in the dock.
    public static func moving(_ id: ItemID, by offset: Int, in ids: [ItemID]) -> [ItemID] {
        guard let index = ids.firstIndex(of: id) else { return ids }
        var moved = ids
        moved.remove(at: index)
        moved.insert(id, at: min(max(index + offset, 0), moved.count))
        return moved
    }
}
