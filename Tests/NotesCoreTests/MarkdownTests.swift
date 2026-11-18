import Testing
@testable import NotesCore

struct MarkdownTests {
    private func roundTrip(_ markdown: String) -> String {
        MarkdownSerializer.serialize(MarkdownParser.parse(markdown))
    }

    @Test(arguments: [
        "# One\n\n## Two\n\n### Three",
        "- a\n- b\n  - nested",
        "1. one\n2. two\n   1. inner",
        "1. a\n   - b\n2. c",
        "- a\n  1. b\n- c",
        "- [ ] todo\n- [x] done\n  - [ ] sub",
        "- a\n  b",
        "```js\nconst a = 1;\n\nreturn a;\n```",
        "[link](https://example.com) and **bold** *it* ~~gone~~ `code` <u>under</u>",
        "**bold [link](https://x.y) tail**",
        "<u>**both**</u> and ***bi*** and [Foo](https://en.wikipedia.org/wiki/Foo_\\(bar\\))",
        "> quote\n> line two\n>\n> second paragraph",
        "before\n\n---\n\nafter",
        "- a\n\npara\n\n1. b",
        "line one\nline two",
        "hard  \nbreak"
    ])
    func roundTripsCanonical(_ markdown: String) {
        #expect(roundTrip(markdown) == markdown)
    }

    @Test(arguments: [
        ("* item", "- item"),
        ("+ a\n+ b", "- a\n- b"),
        ("1) x", "1. x"),
        ("3. a\n7. b", "1. a\n2. b"),
        ("__bold__ _it_", "**bold** *it*"),
        ("Title\n=====", "# Title"),
        ("***", "---"),
        ("~~~py\nx\n~~~", "```py\nx\n```"),
        ("    indented", "```\nindented\n```"),
        ("- a\n\n- b", "- a\n- b"),
        ("a\\\nb", "a  \nb"),
        ("[Foo](https://x.y/Foo_(bar))", "[Foo](https://x.y/Foo_\\(bar\\))"),
        ("- [x] t\n\n1. o\n\n- b", "- [x] t\n1. o\n- b"),
        ("<https://x.com>", "[https://x.com](https://x.com)"),
        ("![alt](img.png) <span>x</span>", "!\\[alt\\](img.png) \\<span>x\\</span>"),
        ("<u>open", "\\<u>open"),
        ("<div>\nhi\n</div>", "\\<div>\nhi\n\\</div>"),
        ("> quote\n>\n> - item", "> quote\n>\n> \\- item"),
        ("don't -- \"quote\"", "don't -- \"quote\"")
    ])
    func normalisesOnceThenStable(_ input: String, _ expected: String) {
        let once = roundTrip(input)
        #expect(once == expected)
        #expect(roundTrip(once) == once)
    }

    @Test(arguments: [
        ([Inline.bold([.text("a ")]), .text("x")], "**a** x"),
        ([.text("a"), .italic([.text(" b")])], "a *b*"),
        ([.text("a"), .strike([.text(" ")]), .text("b")], "a b"),
        ([.bold([.text("a"), .hardBreak]), .text("b")], "**a**  \nb"),
        ([.bold([.text("a")]), .bold([.text("b")])], "**ab**"),
        ([.bold([.italic([.text("a")])]), .bold([.italic([.text("b ")])]), .text("c")], "***ab*** c"),
        ([.link(href: "https://x.y/a)b(", [.text("l")])], "[l](https://x.y/a\\)b\\()")
    ])
    func serializesValidCommonMark(_ inlines: [Inline], _ expected: String) {
        let markdown = MarkdownSerializer.serialize([.paragraph(inlines)])
        #expect(markdown == expected)
        #expect(roundTrip(markdown) == markdown)
    }

    @Test(arguments: [
        (Block.paragraph([.text("**x**")]), "\\*\\*x\\*\\*"),
        (.paragraph([.text("_a_ ~~s~~ <u>u</u>")]), "\\_a\\_ \\~\\~s\\~\\~ \\<u>u\\</u>"),
        (.paragraph([.text("`c`")]), "\\`c\\`"),
        (.paragraph([.text("[x](y)")]), "\\[x\\](y)"),
        (.list(kind: .bullet, items: [ListItem([.text("[x] not done")])]), "- \\[x\\] not done"),
        (.paragraph([.text("# not heading")]), "\\# not heading"),
        (.paragraph([.text("1. not a list")]), "1\\. not a list"),
        (.paragraph([.text("a"), .softBreak, .text("- b"), .softBreak, .text("> c")]), "a\n\\- b\n\\> c"),
        (.heading(level: 1, [.text("#")]), "# \\#"),
        (.paragraph([.text("a\\b\\"), .softBreak, .text("c")]), "a\\\\b\\\\\nc"),
        (.paragraph([.text("-5 #tag 1.5 a - b")]), "-5 #tag 1.5 a - b")
    ])
    func escapesLiteralText(_ block: Block, _ expected: String) {
        let markdown = MarkdownSerializer.serialize([block])
        #expect(markdown == expected)
        #expect(MarkdownParser.parse(markdown) == [block])
        #expect(roundTrip(markdown) == markdown)
    }

    /// An empty paragraph is dropped, so the lists around it read back as one list; it must be numbered as one.
    @Test func listsAroundDroppedParagraphNumberAsOne() {
        let item = { (text: String) in ListItem([.text(text)]) }
        let markdown = MarkdownSerializer.serialize([
            .list(kind: .ordered, items: [item("a")]), .paragraph([]), .list(kind: .ordered, items: [item("b")])
        ])
        #expect(markdown == "1. a\n2. b")
        #expect(MarkdownParser.parse(markdown) == [.list(kind: .ordered, items: [item("a"), item("b")])])
    }

    @Test func escapedHrefParsesBack() {
        #expect(MarkdownParser.parse("[l](https://x.y/a\\)b\\()") == [
            .paragraph([.link(href: "https://x.y/a)b(", [.text("l")])])
        ])
    }

    @Test func parsesHardBreak() {
        #expect(MarkdownParser.parse("a  \nb\\\nc\nd") == [
            .paragraph([.text("a"), .hardBreak, .text("b"), .hardBreak, .text("c"), .softBreak, .text("d")])
        ])
    }

    @Test func tableDegradesToStableText() {
        let once = roundTrip("| a | b |\n|---|---|\n| 1 | 2 |")
        #expect(once.contains("a") && once.contains("2"))
        #expect(roundTrip(once) == once)
    }

    @Test func parsesFlatListsWithIndentAndCheckbox() {
        #expect(MarkdownParser.parse("- [x] t\n  1. o\n- b") == [
            .list(kind: .bullet, items: [ListItem(checked: true, [.text("t")])]),
            .list(kind: .ordered, items: [ListItem(indent: 1, [.text("o")])]),
            .list(kind: .bullet, items: [ListItem([.text("b")])])
        ])
    }

    @Test func parsesUnderlineAndMarks() {
        #expect(MarkdownParser.parse("<u>a *b*</u> `c` [d](e)") == [
            .paragraph([
                .underline([.text("a "), .italic([.text("b")])]),
                .text(" "), .code("c"), .text(" "), .link(href: "e", [.text("d")])
            ])
        ])
    }

    @Test func plainTextJoinsBlocksAndListItems() {
        let markdown = "# Title\n\nPara  \nbreak\n\n- a\n- b\n  - c\n\n1. d\n\n> q\n>\n> r\n\n---\n\n```\ncode\n```"
        let blocks = MarkdownParser.parse(markdown)
        #expect(MarkdownSerializer.plainText(blocks) == "Title\n\nPara\nbreak\n\na\nb\nc\nd\n\nq\nr\n\ncode")
    }

    @Test func firstLine() {
        #expect(MarkdownSerializer.firstLine(of: "  Title \nbody") == "Title")
        #expect(MarkdownSerializer.firstLine(of: "\n  \n  Second  \n") == "Second")
        #expect(MarkdownSerializer.firstLine(of: " \n ") == "")
    }
}
