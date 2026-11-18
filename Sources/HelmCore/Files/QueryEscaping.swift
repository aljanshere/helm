import Foundation

/// Turns typed text into a Spotlight file-name query. The text is a trust boundary: an unescaped `"` ends the
/// quoted value, so `a"b` would otherwise inject query syntax and match most of the disk.
public enum QueryEscaping {
    private static let special: Set<Character> = ["\\", "\"", "*", "?"]

    /// `kMDItemFSName == "*<text>*"cd`, or nil when the text is only spaces. Non-ASCII text passes through as typed,
    /// because the `d` flag already matches composed and decomposed accents alike.
    public static func fileNamePredicate(for text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        return "kMDItemFSName == \"*\(escape(trimmed))*\"cd"
    }

    static func escape(_ text: String) -> String {
        String(text.flatMap { special.contains($0) ? ["\\", $0] : [$0] })
    }
}
