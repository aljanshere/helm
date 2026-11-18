/// Splits a message into prose and fenced code blocks. `AttributedString(markdown:)` renders the prose inline; code
/// keeps its lines as typed. A fence still open while a reply streams runs to the end of the text.
public enum ChatMarkdown {
    public enum Block: Equatable, Sendable {
        case prose(String)
        case code(String)
    }

    public static func blocks(_ text: String) -> [Block] {
        var blocks: [Block] = []
        var lines: [Substring] = []
        var inCode = false
        func close() {
            let body = lines.joined(separator: "\n")
            if inCode {
                blocks.append(.code(body))
            } else if !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                blocks.append(.prose(body))
            }
            lines = []
        }
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            guard line.trimmingCharacters(in: .whitespaces).hasPrefix("```") else {
                lines.append(line)
                continue
            }
            close()
            inCode.toggle()
        }
        close()
        return blocks
    }
}
