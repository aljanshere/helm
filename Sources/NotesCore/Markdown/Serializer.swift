import Foundation

public enum MarkdownSerializer {
    public static func serialize(_ blocks: [Block]) -> String {
        var list = ListWriter()
        return join(blocks, quoteSeparator: "\n>\n") { block in
            let rendered = markdown(block, list: &list)
            // A dropped (empty) block leaves the lists around it adjacent, so they read back as one: keep counting.
            if case .list = block {} else if !rendered.isEmpty { list = ListWriter() }
            return rendered
        }
    }

    public static func plainText(_ blocks: [Block]) -> String {
        join(blocks, quoteSeparator: "\n") { block in
            switch block {
            case let .paragraph(content), let .heading(_, content), let .quote(content): text(content)
            case let .list(_, items): items.map { text($0.content) }.joined(separator: "\n")
            case let .code(_, code): code
            case .rule: ""
            }
        }
    }

    public static func firstLine(of text: String) -> String {
        text.split(whereSeparator: \.isNewline)
            .lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? ""
    }

    /// Blocks joined by a blank line; consecutive lists by a newline; empty blocks dropped.
    private static func join(_ blocks: [Block], quoteSeparator: String, render: (Block) -> String) -> String {
        var out = ""
        var previous: Block?
        for block in blocks {
            let rendered = render(block)
            if rendered.isEmpty { continue }
            switch (previous, block) {
            case (nil, _): break
            case (.list?, .list): out += "\n"
            case (.quote?, .quote): out += quoteSeparator
            default: out += "\n\n"
            }
            out += rendered
            previous = block
        }
        return out
    }

    private static func markdown(_ block: Block, list: inout ListWriter) -> String {
        switch block {
        case let .paragraph(content): markdown(content)
        case let .heading(level, content): String(repeating: "#", count: level) + " " + markdown(content)
        case let .quote(content):
            markdown(content).split(separator: "\n", omittingEmptySubsequences: false)
                .map { $0.isEmpty ? ">" : "> " + $0 }
                .joined(separator: "\n")
        case let .list(kind, items): items.map { list.line(kind, $0) }.joined(separator: "\n")
        case let .code(language, code): "```" + (language ?? "") + "\n" + code + "\n```"
        case .rule: "---"
        }
    }

    fileprivate static func markdown(_ inlines: [Inline]) -> String {
        var lineStart = true
        return merged(inlines).map { inline in
            defer { lineStart = inline == .softBreak || inline == .hardBreak }
            return switch inline {
            case let .text(text): escape(text, lineStart: lineStart)
            case let .bold(content): delimit("**", content)
            case let .italic(content): delimit("*", content)
            case let .strike(content): delimit("~~", content)
            case let .underline(content): "<u>" + markdown(content) + "</u>"
            case let .code(code): "`" + code + "`"
            case let .link(href, content):
                "[" + markdown(content) + "](" + href.replacingOccurrences(of: "(", with: "\\(")
                    .replacingOccurrences(of: ")", with: "\\)") + ")"
            case .softBreak: "\n"
            case .hardBreak: "  \n"
            }
        }.joined()
    }

    // ponytail: every inline marker char is escaped even where CommonMark reads it literally (`snake\_case`);
    // context-aware rules if the noise matters. Nested mark content counts as a line start.
    private static func escape(_ text: String, lineStart: Bool) -> String {
        let escaped = text.replacingOccurrences(of: #"[\\*_`~\[\]<]"#, with: #"\\$0"#, options: .regularExpression)
        guard lineStart else { return escaped }
        return escaped
            .replacingOccurrences(of: #"^( *)(?=>|[-+#]+(?:\s|$))"#, with: #"$1\\"#, options: .regularExpression)
            .replacingOccurrences(of: #"^( *\d+)(?=[.)](?:\s|$))"#, with: #"$1\\"#, options: .regularExpression)
    }

    /// `**a****b**` is not one run in CommonMark, so identical neighbouring delimiter marks merge.
    private static func merged(_ inlines: [Inline]) -> [Inline] {
        inlines.reduce(into: []) { out, inline in
            switch (out.last, inline) {
            case let (.bold(head)?, .bold(tail)): out[out.count - 1] = .bold(head + tail)
            case let (.italic(head)?, .italic(tail)): out[out.count - 1] = .italic(head + tail)
            case let (.strike(head)?, .strike(tail)): out[out.count - 1] = .strike(head + tail)
            default: out.append(inline)
            }
        }
    }

    /// `**a **` is not emphasis in CommonMark, so edge whitespace moves outside the delimiters; blank runs drop them.
    private static func delimit(_ delimiter: String, _ content: [Inline]) -> String {
        let body = markdown(content)
        let lead = body.prefix(while: \.isWhitespace).count
        guard lead < body.count else { return body }
        let trail = body.reversed().prefix(while: \.isWhitespace).count
        return String(body.prefix(lead)) + delimiter + body.dropFirst(lead).dropLast(trail) + delimiter
            + body.suffix(trail)
    }

    private static func text(_ inlines: [Inline]) -> String {
        inlines.map { inline in
            switch inline {
            case let .text(text), let .code(text): text
            case let .bold(content), let .italic(content), let .strike(content), let .underline(content),
                 let .link(_, content):
                text(content)
            case .softBreak, .hardBreak: "\n"
            }
        }.joined()
    }
}

/// Nested items indent by the parent marker width (2 for `- `, 3 for `1. `) so CommonMark keeps them nested;
/// ordered items are renumbered from 1 per run at each indent.
private struct ListWriter {
    var widths: [Int] = []
    var numbers: [Int] = []

    mutating func line(_ kind: ListKind, _ item: ListItem) -> String {
        let depth = item.indent
        widths = Array(widths.prefix(depth)) + Array(repeating: 2, count: max(0, depth - widths.count))
        numbers = Array(numbers.prefix(depth + 1)) + Array(repeating: 0, count: max(0, depth + 1 - numbers.count))
        numbers[depth] = kind == .ordered ? numbers[depth] + 1 : 0
        let marker = kind == .ordered ? "\(numbers[depth]). " : "- "
        let pad = String(repeating: " ", count: widths.reduce(0, +))
        let continuation = pad + String(repeating: " ", count: marker.count)
        widths.append(marker.count)
        let checkbox = item.checked.map { $0 ? "[x] " : "[ ] " } ?? ""
        let lines = MarkdownSerializer.markdown(item.content).split(separator: "\n", omittingEmptySubsequences: false)
        return ([pad + marker + checkbox + lines[0]] + lines.dropFirst().map { $0.isEmpty ? "" : continuation + $0 })
            .joined(separator: "\n")
    }
}
