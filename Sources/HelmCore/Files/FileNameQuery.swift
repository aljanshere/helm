import Foundation

/// File search text that may hold part of a path, as copied from a terminal: `out/preview.mp4`. A name never holds a
/// `/` and Spotlight cannot query the path, so Spotlight searches for the name after the last `/`, and the text before
/// it keeps the files whose folder ends with it.
public struct FileNameQuery: Equatable, Sendable {
    /// The text after the last `/`, or the whole text, without spaces around it.
    public let name: String
    /// The text before the last `/` with its `.`, `..`, and empty parts resolved, such as `out` for `./out` or
    /// `proj/out`; nil when the text holds no `/` or the folder resolves to nothing, as in `./x`.
    public let folder: String?

    public init(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let slash = trimmed.lastIndex(of: "/") else {
            (name, folder) = (trimmed, nil)
            return
        }
        name = trimmed[trimmed.index(after: slash)...].trimmingCharacters(in: .whitespaces)
        let typed = trimmed[..<slash]
        // A `..` above the typed folder names a folder the text does not show, so it only drops out.
        let parts = typed.split(separator: "/").reduce(into: [Substring]()) { parts, part in
            switch part {
            case ".": break
            case "..": _ = parts.popLast()
            default: parts.append(part)
            }
        }
        let resolved = parts.joined(separator: "/")
        if trimmed.hasPrefix("/") {
            folder = "/" + resolved
        } else {
            folder = resolved.isEmpty ? nil : resolved
        }
    }

    /// Whether the file's folder ends with `folder` at a `/`, ignoring case and diacritics, so `out` keeps
    /// `~/proj/out` and not `~/proj/checkout`. A folder from `/` or `~` is the whole folder.
    public func holds(_ file: FileResult) -> Bool {
        guard let folder else { return true }
        if folder == "~" || folder.hasPrefix("~/") {
            return file.parentPath.compare(folder, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        let end = folder.hasPrefix("/") ? folder : "/" + folder
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .anchored, .backwards]
        return file.url.deletingLastPathComponent().path.range(of: end, options: options) != nil
    }
}
