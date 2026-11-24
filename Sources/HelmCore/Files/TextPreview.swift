import Foundation

/// The start of a text file, as the Search Files preview shows it.
public enum TextPreview {
    /// The preview reads this many bytes at most, so a large file costs no more than a small one.
    public static let byteLimit = 4096

    /// The text of a file's first bytes, or nil when they are not UTF-8 text. A cut at `byteLimit` can split a
    /// character, so up to three trailing bytes may go.
    public static func text(of head: Data) -> String? {
        guard !head.contains(0) else { return nil }
        for cut in 0...min(3, head.count) {
            if let text = String(data: head.dropLast(cut), encoding: .utf8) { return text }
        }
        return nil
    }
}
