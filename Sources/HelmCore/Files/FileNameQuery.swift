import Foundation

/// File search text that may hold part of a path, as copied from a terminal: `out/preview.mp4`. A name never holds a
/// `/` and Spotlight cannot query the path, so Spotlight searches for the name after the last `/`, and the text before
/// it keeps the files whose folder ends with it.
public struct FileNameQuery: Equatable, Sendable {
    /// The text after the last `/`, or the whole text, without spaces around it.
    public let name: String
    /// The text before the last `/`, such as `out` or `proj/out`; nil when the text holds no `/`.
    public let folder: String?

    public init(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let slash = trimmed.lastIndex(of: "/") else {
            (name, folder) = (trimmed, nil)
            return
        }
        name = trimmed[trimmed.index(after: slash)...].trimmingCharacters(in: .whitespaces)
        folder = String(trimmed[..<slash])
    }

    /// Whether the file's folder ends with `folder` at a `/`, ignoring case and diacritics, so `out` keeps
    /// `~/proj/out` and not `~/proj/checkout`.
    public func holds(_ file: FileResult) -> Bool {
        guard let folder else { return true }
        let end = folder.hasPrefix("/") ? folder : "/" + folder
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .anchored, .backwards]
        return file.url.deletingLastPathComponent().path.range(of: end, options: options) != nil
    }
}
