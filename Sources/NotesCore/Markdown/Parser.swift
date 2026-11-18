import Markdown

public enum MarkdownParser {
    public static func parse(_ markdown: String) -> [Block] {
        Document(parsing: markdown, options: .disableSmartOpts).children.flatMap(blocks)
    }

    private static func blocks(_ markup: Markup) -> [Block] {
        switch markup {
        case let paragraph as Paragraph:
            [.paragraph(inlines(paragraph))]
        case let heading as Heading:
            [.heading(level: heading.level, inlines(heading))]
        case let quote as BlockQuote:
            quote.children.map { .quote(($0 as? Paragraph).map(inlines) ?? raw($0)) }
        case let list as ListItemContainer:
            flatten(list, indent: 0).reduce(into: []) { blocks, entry in
                guard case .list(entry.kind, var items) = blocks.last else {
                    return blocks.append(.list(kind: entry.kind, items: [entry.item]))
                }
                items.append(entry.item)
                blocks[blocks.count - 1] = .list(kind: entry.kind, items: items)
            }
        case let code as CodeBlock:
            [.code(language: code.language, code.code.hasSuffix("\n") ? String(code.code.dropLast()) : code.code)]
        case is ThematicBreak:
            [.rule]
        default:
            [.paragraph(raw(markup))]
        }
    }

    // ponytail: item content after a nested list moves before it; flat model has one paragraph per item.
    private static func flatten(_ list: ListItemContainer, indent: Int) -> [(kind: ListKind, item: ListItem)] {
        let kind: ListKind = list is OrderedList ? .ordered : .bullet
        return list.listItems.flatMap { item in
            var content: [Inline] = []
            var nested: [(kind: ListKind, item: ListItem)] = []
            for child in item.children {
                if let sublist = child as? ListItemContainer {
                    nested += flatten(sublist, indent: indent + 1)
                    continue
                }
                if !content.isEmpty { content.append(.softBreak) }
                content += (child as? Paragraph).map(inlines) ?? raw(child)
            }
            let checked = item.checkbox.map { $0 == .checked }
            return [(kind, ListItem(indent: indent, checked: checked, content))] + nested
        }
    }

    /// Unsupported markup keeps its markdown source as text, so saving doesn't drop it.
    private static func raw(_ markup: Markup) -> [Inline] {
        let lines = markup.detachedFromParent.format().split(separator: "\n", omittingEmptySubsequences: false)
        return Array(lines.map { [Inline.text(String($0))] }.joined(separator: [.softBreak]))
    }

    private static func inlines(_ container: Markup) -> [Inline] {
        // `<u>` and `</u>` arrive as separate InlineHTML siblings.
        var stack: [[Inline]] = [[]]
        for child in container.children {
            switch (child as? InlineHTML)?.rawHTML {
            case "<u>":
                stack.append([])
            case "</u>" where stack.count > 1:
                let inner = stack.removeLast()
                stack[stack.count - 1].append(.underline(inner))
            default:
                stack[stack.count - 1].append(inline(child))
            }
        }
        while stack.count > 1 {
            let inner = stack.removeLast()
            stack[stack.count - 1] += [.text("<u>")] + inner
        }
        return stack[0]
    }

    private static func inline(_ markup: Markup) -> Inline {
        switch markup {
        case let text as Text: .text(text.string)
        case let strong as Strong: .bold(inlines(strong))
        case let emphasis as Emphasis: .italic(inlines(emphasis))
        case let strike as Strikethrough: .strike(inlines(strike))
        case let code as InlineCode: .code(code.code)
        case let link as Link: .link(href: link.destination ?? "", inlines(link))
        case is SoftBreak: .softBreak
        case is LineBreak: .hardBreak
        default: .text(markup.format())
        }
    }
}
