import AppKit
import NotesCore

/// `[Block]` ⇄ attributed string: one paragraph per block/list item/code line; soft breaks are U+2028.
enum Bridge {
    static let lineSeparator = "\u{2028}"

    static func fromMarkdown(_ markdown: String, zoom: Double) -> NSAttributedString {
        attributedString(from: MarkdownParser.parse(markdown), zoom: zoom)
    }

    static func toMarkdown(_ text: NSAttributedString) -> String {
        MarkdownSerializer.serialize(blocks(from: text))
    }

    static func attributedString(from blocks: [Block], zoom: Double) -> NSAttributedString {
        var group = 0
        let paragraphs: [(BlockAttr, [Inline])] = blocks.flatMap { block -> [(BlockAttr, [Inline])] in
            switch block {
            case let .paragraph(content): return [(.paragraph, content)]
            case let .heading(level, content): return [(.heading(level), content)]
            case let .quote(content): return [(.quote, content)]
            case let .list(kind, items): return items.map { (blockAttr(kind, $0), $0.content) }
            case let .code(language, code):
                group += 1
                return code.split(separator: "\n", omittingEmptySubsequences: false)
                    .map { [group] in (.code(language: language, group: group), [.text(String($0))]) }
            case .rule: return [(.rule, [])]
            }
        }
        let out = NSMutableAttributedString()
        for (index, (block, content)) in paragraphs.enumerated() {
            let start = out.length
            append(content, [:], to: out)
            // An empty last paragraph still needs a character to carry its block (e.g. a trailing rule).
            if index < paragraphs.count - 1 || out.length == start { out.append(NSAttributedString(string: "\n")) }
            out.addAttribute(.noteBlock, value: block, range: NSRange(location: start, length: out.length - start))
        }
        Styler.restyle(out, in: NSRange(location: 0, length: out.length), zoom: zoom)
        return out
    }

    static func blocks(from text: NSAttributedString) -> [Block] {
        var blocks: [Block] = []
        var previous: BlockAttr?
        let string = text.string as NSString
        string.enumerateSubstrings(
            in: NSRange(location: 0, length: string.length), options: [.byParagraphs, .substringNotRequired]
        ) { _, range, paragraph, _ in
            let block = text.attribute(.noteBlock, at: paragraph.location, effectiveRange: nil) as? BlockAttr
                ?? .paragraph
            defer { previous = block }
            let content = inlines(text, range)
            switch block {
            case .paragraph: blocks.append(.paragraph(content))
            case let .heading(level): blocks.append(.heading(level: level, content))
            case .quote: blocks.append(.quote(content))
            case let .bullet(indent): appendItem(.bullet, ListItem(indent: indent, content), to: &blocks)
            case let .ordered(indent): appendItem(.ordered, ListItem(indent: indent, content), to: &blocks)
            case let .task(indent, checked):
                appendItem(.bullet, ListItem(indent: indent, checked: checked, content), to: &blocks)
            case let .code(language, _):
                let line = string.substring(with: range)
                if previous == block, case let .code(_, code) = blocks.last {
                    blocks[blocks.count - 1] = .code(language: language, code + "\n" + line)
                } else {
                    blocks.append(.code(language: language, line))
                }
            case .rule: blocks.append(.rule)
            }
        }
        return blocks
    }

    private static func blockAttr(_ kind: ListKind, _ item: ListItem) -> BlockAttr {
        if let checked = item.checked { return .task(indent: item.indent, checked: checked) }
        return kind == .ordered ? .ordered(indent: item.indent) : .bullet(indent: item.indent)
    }

    private static func appendItem(_ kind: ListKind, _ item: ListItem, to blocks: inout [Block]) {
        guard case .list(kind, var items) = blocks.last else { return blocks.append(.list(kind: kind, items: [item])) }
        items.append(item)
        blocks[blocks.count - 1] = .list(kind: kind, items: items)
    }

    private static func append(
        _ inlines: [Inline], _ attributes: [NSAttributedString.Key: Any], to out: NSMutableAttributedString
    ) {
        for inline in inlines {
            let marked = { (key: NSAttributedString.Key, value: Any) in attributes.merging([key: value]) { $1 } }
            switch inline {
            case let .text(text): out.append(NSAttributedString(string: text, attributes: attributes))
            case let .code(code): out.append(NSAttributedString(string: code, attributes: marked(.noteCode, true)))
            // ponytail: a hard break reads back as a soft break; add a distinct separator if the difference matters.
            case .softBreak, .hardBreak: out.append(NSAttributedString(string: lineSeparator, attributes: attributes))
            case let .bold(content): append(content, marked(.noteBold, true), to: out)
            case let .italic(content): append(content, marked(.noteItalic, true), to: out)
            case let .strike(content): append(content, marked(.noteStrike, true), to: out)
            case let .underline(content): append(content, marked(.noteUnderline, true), to: out)
            case let .link(href, content): append(content, marked(.noteLink, href), to: out)
            }
        }
    }

    // MARK: - Inline runs → nested marks

    /// Wrapping marks in tie-break order: on equal run length the earlier one is outermost.
    private enum Mark: Hashable {
        case link(String), underline, strike, bold, italic

        var order: Int {
            switch self {
            case .link: 0
            case .underline: 1
            case .strike: 2
            case .bold: 3
            case .italic: 4
            }
        }

        func wrap(_ content: [Inline]) -> Inline {
            switch self {
            case let .link(href): .link(href: href, content)
            case .underline: .underline(content)
            case .strike: .strike(content)
            case .bold: .bold(content)
            case .italic: .italic(content)
            }
        }
    }

    private struct Segment {
        var text: String
        var marks: Set<Mark>
        var code: Bool
    }

    private static func inlines(_ text: NSAttributedString, _ range: NSRange) -> [Inline] {
        var chars: [Segment] = []
        text.enumerateAttributes(in: range) { attributes, run, _ in
            var marks: Set<Mark> = []
            if let href = attributes[.noteLink] as? String { marks.insert(.link(href)) }
            if attributes[.noteUnderline] as? Bool == true { marks.insert(.underline) }
            if attributes[.noteStrike] as? Bool == true { marks.insert(.strike) }
            if attributes[.noteBold] as? Bool == true { marks.insert(.bold) }
            if attributes[.noteItalic] as? Bool == true { marks.insert(.italic) }
            let code = attributes[.noteCode] as? Bool == true
            chars += (text.string as NSString).substring(with: run)
                .map { Segment(text: String($0), marks: marks, code: code) }
        }
        moveWhitespaceOutOfMarks(&chars)
        let segments = chars.reduce(into: [Segment]()) { segments, char in
            guard let last = segments.last, last.marks == char.marks, last.code == char.code else {
                return segments.append(char)
            }
            segments[segments.count - 1].text += char.text
        }
        return build(segments[...])
    }

    /// `**a **` is not emphasis in CommonMark, so whitespace at either end of a mark's run leaves the mark.
    private static func moveWhitespaceOutOfMarks(_ chars: inout [Segment]) {
        let isLoose = { (char: Segment) in !char.code && char.text.allSatisfy(\.isWhitespace) }
        for mark in Set(chars.flatMap(\.marks)) {
            var start = 0
            while start < chars.count {
                guard chars[start].marks.contains(mark) else {
                    start += 1
                    continue
                }
                var end = start
                while end < chars.count, chars[end].marks.contains(mark) { end += 1 }
                var lead = start
                while lead < end, isLoose(chars[lead]) {
                    chars[lead].marks.remove(mark)
                    lead += 1
                }
                var trail = end - 1
                while trail >= lead, isLoose(chars[trail]) {
                    chars[trail].marks.remove(mark)
                    trail -= 1
                }
                start = end
            }
        }
    }

    /// The mark with the longest run from the current segment wraps that run; repeat inside and after it.
    private static func build(_ segments: ArraySlice<Segment>) -> [Inline] {
        var out: [Inline] = []
        var index = segments.startIndex
        while index < segments.endIndex {
            let runs = segments[index].marks.sorted { $0.order < $1.order }.map { mark in
                (mark, segments[index...].prefix { $0.marks.contains(mark) }.endIndex)
            }
            guard let (mark, end) = runs.max(by: { $0.1 < $1.1 }) else {
                out += leaf(segments[index])
                index += 1
                continue
            }
            let inner = segments[index..<end].map { segment in
                var segment = segment
                segment.marks.remove(mark)
                return segment
            }
            out.append(mark.wrap(build(inner[...])))
            index = end
        }
        return out
    }

    private static func leaf(_ segment: Segment) -> [Inline] {
        let parts = segment.text.split(separator: lineSeparator, omittingEmptySubsequences: false).map { part in
            part.isEmpty ? [] : [segment.code ? Inline.code(String(part)) : .text(String(part))]
        }
        return Array(parts.joined(separator: [.softBreak]))
    }
}
