/// Settings › Theme: one choice of each for every Helm window, so the launcher and Notes always look the same.

/// The glass behind a window's content. Clear is the launcher's glass of before, the popover material under a 40 %
/// tint; Dark is Notes' glass of before, Liquid Glass under a 45 % tint with a deeper top.
public enum ThemeGlass: String, CaseIterable, Sendable {
    case clear, dark
}

/// Light or Dark for every Helm window, or System to follow macOS.
public enum ThemeAppearance: String, CaseIterable, Sendable {
    case system, light, dark
}

/// The color of the caret, the text selection, switches, and the Notes on buttons. System follows the macOS accent
/// color.
public enum ThemeAccent: String, CaseIterable, Sendable {
    case system, blue, purple, pink, orange, green, graphite
}

extension SettingKey where Value == ThemeGlass {
    public static var themeGlass: Self { .choice("theme_glass", default: .clear) }
}

extension SettingKey where Value == ThemeAppearance {
    public static var themeAppearance: Self { .choice("theme_appearance", default: .system) }
}

extension SettingKey where Value == ThemeAccent {
    public static var themeAccent: Self { .choice("theme_accent", default: .system) }
}

extension SettingKey where Value: RawRepresentable<String> {
    /// A choice stored as its raw value; an unknown value reads as the default.
    static func choice(_ name: String, default value: Value) -> Self {
        Self(name: name, defaultValue: value, parse: { Value(rawValue: $0) }, format: \.rawValue)
    }
}
