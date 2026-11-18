import Foundation
import GRDB

public struct ItemPreferences: Equatable, Sendable {
    public let item: ItemID
    public var alias: Alias?
    public var hotkey: KeyCombo?
    /// nil means not a favorite. Favorites show in ascending order.
    public var favoriteOrder: Double?
    public var isEnabled: Bool
    public var fallbackOrder: Double?

    public init(
        item: ItemID, alias: Alias? = nil, hotkey: KeyCombo? = nil, favoriteOrder: Double? = nil,
        isEnabled: Bool = true, fallbackOrder: Double? = nil
    ) {
        self.item = item
        self.alias = alias
        self.hotkey = hotkey
        self.favoriteOrder = favoriteOrder
        self.isEnabled = isEnabled
        self.fallbackOrder = fallbackOrder
    }
}

public enum HotkeyOwner: Equatable, Sendable {
    case launcher
    case item(ItemID)
}

/// The `item_preferences` table, read once at launch and written through on every change.
@MainActor
public final class PreferencesRepository {
    private let writer: any DatabaseWriter
    public private(set) var all: [ItemID: ItemPreferences]

    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        let rows = try writer.read { db in try Row.fetchAll(db, sql: "SELECT * FROM item_preferences") }
        all = Dictionary(uniqueKeysWithValues: rows.map { row in
            let item = ItemID(row["item_id"])
            let preferences = ItemPreferences(
                item: item,
                alias: (row["alias"] as String?).flatMap(Alias.init),
                hotkey: (row["hotkey"] as String?).flatMap(KeyCombo.init),
                favoriteOrder: row["favorite_order"],
                isEnabled: row["is_enabled"],
                fallbackOrder: row["fallback_order"]
            )
            return (item, preferences)
        })
    }

    nonisolated static func createTable(_ db: Database) throws {
        try db.execute(sql: """
            CREATE TABLE item_preferences (
                item_id TEXT NOT NULL PRIMARY KEY,
                alias TEXT,
                hotkey TEXT,
                favorite_order REAL,
                is_enabled INTEGER NOT NULL DEFAULT 1,
                fallback_order REAL
            ) STRICT, WITHOUT ROWID;
            CREATE UNIQUE INDEX item_preferences_alias ON item_preferences(alias) WHERE alias IS NOT NULL;
            CREATE UNIQUE INDEX item_preferences_hotkey ON item_preferences(hotkey) WHERE hotkey IS NOT NULL;
            """)
    }

    public subscript(item: ItemID) -> ItemPreferences {
        all[item] ?? ItemPreferences(item: item)
    }

    /// Writes the rows in order in one transaction, so clearing a hotkey before giving it to another item passes the
    /// unique index. A unique alias or hotkey clash throws and changes nothing.
    public func save(_ changes: [ItemPreferences]) throws {
        try writer.write { db in
            for preferences in changes {
                try db.execute(
                    sql: """
                        INSERT INTO item_preferences
                            (item_id, alias, hotkey, favorite_order, is_enabled, fallback_order)
                        VALUES (?, ?, ?, ?, ?, ?)
                        ON CONFLICT(item_id) DO UPDATE SET alias = excluded.alias, hotkey = excluded.hotkey,
                            favorite_order = excluded.favorite_order, is_enabled = excluded.is_enabled,
                            fallback_order = excluded.fallback_order
                        """,
                    arguments: [
                        preferences.item.raw, preferences.alias?.text, preferences.hotkey?.description,
                        preferences.favoriteOrder, preferences.isEnabled, preferences.fallbackOrder
                    ]
                )
            }
        }
        for preferences in changes { all[preferences.item] = preferences }
    }

    /// Frees the alias and hotkey of an item that no longer exists.
    public func remove(_ item: ItemID) throws {
        try writer.write { db in
            try db.execute(sql: "DELETE FROM item_preferences WHERE item_id = ?", arguments: [item.raw])
        }
        all[item] = nil
    }

    public var favorites: [ItemID] {
        all.values.compactMap { preferences in preferences.favoriteOrder.map { (preferences.item, $0) } }
            .sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// A new favorite goes to the end of the Favorites section.
    public func toggleFavorite(_ item: ItemID) throws {
        var preferences = self[item]
        let last = all.values.compactMap(\.favoriteOrder).max()
        preferences.favoriteOrder = preferences.favoriteOrder == nil ? (last ?? 0) + 1 : nil
        try save([preferences])
    }

    /// Moves a favorite one place up (`offset` -1) or down (+1) among the `visible` favorites by giving it an order
    /// past its visible neighbor's, so hidden favorites (disabled or uninstalled) never take the swap. Returns false
    /// when the item is not a visible favorite or is already at that end.
    public func moveFavorite(_ item: ItemID, by offset: Int, among visible: Set<ItemID>) throws -> Bool {
        let order = favorites.filter(visible.contains)
        guard let index = order.firstIndex(of: item), order.indices.contains(index + offset) else { return false }
        let neighbor = self[order[index + offset]].favoriteOrder ?? 0
        let beyond = order.indices.contains(index + 2 * offset)
            ? self[order[index + 2 * offset]].favoriteOrder ?? 0
            : neighbor + Double(offset)
        var preferences = self[item]
        preferences.favoriteOrder = (neighbor + beyond) / 2
        try save([preferences])
        return true
    }

    /// A new fallback goes to the end of the fallback order.
    public func setFallback(_ isOn: Bool, for item: ItemID) throws {
        var preferences = self[item]
        guard isOn != (preferences.fallbackOrder != nil) else { return }
        preferences.fallbackOrder = isOn ? (all.values.compactMap(\.fallbackOrder).max() ?? 0) + 1 : nil
        try save([preferences])
    }

    /// Gives the fallbacks in `order` the orders 1, 2, 3, and so on, in one transaction.
    public func orderFallbacks(_ order: [ItemID]) throws {
        try save(order.enumerated().map { index, item in
            var preferences = self[item]
            preferences.fallbackOrder = Double(index + 1)
            return preferences
        })
    }

    /// Pass a nil `item` and `launcher` to ask which item holds keys the launcher hotkey wants.
    public func owner(of combo: KeyCombo, excluding item: ItemID?, launcher: KeyCombo?) -> HotkeyOwner? {
        if combo == launcher { return .launcher }
        return all.values.first { $0.hotkey == combo && $0.item != item }.map { .item($0.item) }
    }

    public func owner(of alias: Alias, excluding item: ItemID) -> ItemID? {
        all.values.first { $0.alias == alias && $0.item != item }?.item
    }
}
