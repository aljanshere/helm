import Foundation

/// How long unpinned clipboard entries live, in days; 0 keeps them forever.
public enum ClipboardRetention {
    public static let choices = [1, 7, 30, 90, 365, 0]
    public static let purgeInterval: TimeInterval = 86_400

    public static func title(days: Int) -> String {
        switch days {
        case 0: "Unlimited"
        case 1: "1 Day"
        case 7: "7 Days"
        case 30: "1 Month"
        case 90: "3 Months"
        case 365: "1 Year"
        default: "\(days) Days"
        }
    }

    /// Entries last copied before the cutoff expire; nil when nothing expires.
    public static func cutoff(days: Int, now: Date) -> Date? {
        days == 0 ? nil : now.addingTimeInterval(-TimeInterval(days) * 86_400)
    }

    /// Returns how many entries expired.
    @discardableResult
    public static func purge(_ repository: ClipboardRepository, days: Int, now: Date = Date()) throws -> Int {
        guard let cutoff = cutoff(days: days, now: now) else { return 0 }
        return try repository.deleteUnpinned(lastCopiedBefore: cutoff)
    }
}

extension SettingKey where Value == Int {
    public static var clipboardRetentionDays: Self {
        Self(
            name: "clipboard_retention_days",
            defaultValue: 90,
            parse: { Int($0).flatMap { ClipboardRetention.choices.contains($0) ? $0 : nil } },
            format: { String($0) }
        )
    }
}

extension SettingKey where Value == Bool {
    /// Whether copies that `SecretDetector` flags stay out of the history.
    public static var clipboardSkipSecrets: Self {
        Self(name: "clipboard_skip_secrets", defaultValue: true, parse: { Bool($0) }, format: { String($0) })
    }
}

extension SettingKey where Value == [String] {
    /// Bundle identifiers whose copies Helm never stores.
    public static var clipboardIgnoredApps: Self {
        Self(
            name: "clipboard_ignored_apps",
            defaultValue: ["com.apple.Passwords", "com.apple.keychainaccess"],
            parse: { try? JSONDecoder().decode([String].self, from: Data($0.utf8)) },
            format: { (try? JSONEncoder().encode($0)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]" }
        )
    }
}
