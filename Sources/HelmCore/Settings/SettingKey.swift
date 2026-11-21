import Foundation

public struct SettingKey<Value: Sendable>: Sendable {
    public let name: String
    public let defaultValue: Value
    let parse: @Sendable (String) -> Value?
    let format: @Sendable (Value) -> String
}

extension SettingKey where Value == KeyCombo? {
    public static var launcherHotkey: Self {
        Self(
            name: "launcher_hotkey",
            defaultValue: KeyCombo("opt+space"),
            parse: { text in text.isEmpty ? .some(nil) : KeyCombo(text).map { .some($0) } },
            format: { $0?.description ?? "" }
        )
    }
}

extension SettingKey where Value == Bool {
    public static var showMenuBarIcon: Self {
        Self(name: "show_menu_bar_icon", defaultValue: true, parse: { Bool($0) }, format: { String($0) })
    }

    public static var showFavoritesInCompactMode: Self {
        Self(name: "show_favorites_in_compact_mode", defaultValue: true, parse: { Bool($0) }, format: { String($0) })
    }

    /// True only in a data folder `HelmDatabase.open` created, until the onboarding is finished or skipped.
    public static var showOnboarding: Self {
        Self(name: "show_onboarding", defaultValue: false, parse: { Bool($0) }, format: { String($0) })
    }
}

extension SettingKey where Value == [String: CGPoint] {
    /// Dragged panel places by display UUID, each a `PanelFrame.offset(of:on:)`.
    public static var panelPositions: Self {
        Self(
            name: "panel_positions",
            defaultValue: [:],
            parse: { try? JSONDecoder().decode([String: CGPoint].self, from: Data($0.utf8)) },
            format: { value in
                let encoder = JSONEncoder()
                encoder.outputFormatting = .sortedKeys
                return (try? encoder.encode(value)).flatMap { String(bytes: $0, encoding: .utf8) } ?? "{}"
            }
        )
    }
}

extension SettingKey where Value == [ItemID] {
    /// The dock's items in order (docs/spec.md, Dock).
    public static var dockItems: Self {
        Self(
            name: "dock_items",
            defaultValue: ["cmd:helm.clipboard-history", "cmd:helm.ai-chat", "cmd:helm.search-emoji",
                           "app:com.apple.calculator"].map(ItemID.init),
            parse: { text in
                (try? JSONDecoder().decode([String].self, from: Data(text.utf8))).map { $0.map(ItemID.init) }
            },
            format: { ids in
                (try? JSONEncoder().encode(ids.map(\.raw))).flatMap { String(bytes: $0, encoding: .utf8) } ?? "[]"
            }
        )
    }
}

extension SettingKey where Value == WindowMode {
    public static var windowMode: Self {
        Self(name: "window_mode", defaultValue: .default, parse: { WindowMode(rawValue: $0) }, format: \.rawValue)
    }
}

extension SettingKey where Value == Int {
    /// Seconds, from `docs/spec.md` Pop to root.
    public static var popToRootTimeoutChoices: [Int] { [0, 5, 15, 30, 60, 90, 120, 180] }

    public static var popToRootTimeout: Self {
        Self(
            name: "pop_to_root_timeout",
            defaultValue: 90,
            parse: { Int($0).flatMap { popToRootTimeoutChoices.contains($0) ? $0 : nil } },
            format: { String($0) }
        )
    }
}
