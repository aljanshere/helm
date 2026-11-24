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

    /// The name queries for the text, closest first: the name itself or with an extension, names that start with it,
    /// names with a word that starts with it (the `w` flag), then names that hold it. Spotlight hands over names in
    /// no set order, so with thousands of names that hold the text, only the narrower queries make sure the closest
    /// names arrive. The last query scans every name; the others read the index and answer several times sooner.
    public static func fileNamePredicates(for text: String) -> [String]? {
        guard let holds = fileNamePredicate(for: text) else { return nil }
        let name = escape(text.trimmingCharacters(in: .whitespaces))
        return [
            "kMDItemFSName == \"\(name)\"cd || kMDItemFSName == \"\(name).*\"cd",
            "kMDItemFSName == \"\(name)*\"cd",
            "kMDItemFSName == \"\(name)*\"cdw",
            holds
        ]
    }

    static func escape(_ text: String) -> String {
        String(text.flatMap { special.contains($0) ? ["\\", $0] : [$0] })
    }
}
