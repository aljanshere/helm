import Foundation

/// A per-item alias: lowercase letters, digits, and spaces. Uppercase input is lowercased and the ends are trimmed.
public struct Alias: Hashable, Sendable {
    private static let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789 ")

    public let text: String

    public init?(_ input: String) {
        let text = input.lowercased().trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, text.unicodeScalars.allSatisfy(Self.allowed.contains) else { return nil }
        self.text = text
    }

    /// How a badge shows the alias, with each space as "␣".
    public var display: String {
        text.replacingOccurrences(of: " ", with: "␣")
    }
}
