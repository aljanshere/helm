/// Splits a message into prose paragraphs and fenced code blocks. `AttributedString(markdown:)` renders the prose
/// inline; code keeps its lines as typed. A fence still open while a reply streams runs to the end of the text.
public enum ChatMarkdown {
    public enum Block: Equatable, Sendable {
        case prose(String)
        case code(String)
    }

    /// Text appended later cannot change `closed`, so a streaming reply draws those blocks once and parses again only
    /// from `openStart`.
    public struct Split: Equatable, Sendable {
        public var closed: [Block]
        /// The last block, which more text can still change; nil while it holds only whitespace.
        public var open: Block?
        public var openStart: Substring.Index
    }

    public static func blocks(_ text: String) -> [Block] {
        let split = split(text[...])
        return split.closed + (split.open.map { [$0] } ?? [])
    }

    /// A prose block ends after a blank line that the next line has followed, and keeps that blank line, so the
    /// blocks joined by a newline read as the text did.
    public static func split(_ text: Substring) -> Split {
        var closed: [Block] = []
        var lines: [Substring] = []
        var inCode = false
        var start = text.startIndex
        func block() -> Block? {
            let body = lines.joined(separator: "\n")
            if inCode { return .code(body) }
            return body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : .prose(body)
        }
        func close() {
            if let done = block() { closed.append(done) }
            lines = []
        }
        let all = text.split(separator: "\n", omittingEmptySubsequences: false)
        for (index, line) in all.enumerated() {
            let isLast = index == all.count - 1
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                close()
                inCode.toggle()
                start = inCode ? line.startIndex : isLast ? text.endIndex : all[index + 1].startIndex
                continue
            }
            if lines.isEmpty, !inCode { start = line.startIndex }
            lines.append(line)
            if !inCode, !isLast, trimmed.isEmpty { close() }
        }
        return Split(closed: closed, open: block(), openStart: start)
    }
}
