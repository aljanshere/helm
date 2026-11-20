import AppKit
import NotesCore

extension MarkFormat {
    var key: NSAttributedString.Key {
        switch self {
        case .bold: .noteBold
        case .italic: .noteItalic
        case .strike: .noteStrike
        case .underline: .noteUnderline
        case .code: .noteCode
        }
    }
}

extension BlockAttr {
    var listFormat: ListFormat? {
        switch self {
        case .bullet: .bullet
        case .ordered: .ordered
        case .task: .task
        default: nil
        }
    }

    var listIndent: Int? {
        switch self {
        case let .bullet(indent), let .ordered(indent), let .task(indent, _): indent
        default: nil
        }
    }

    static func list(_ kind: ListFormat, indent: Int) -> BlockAttr {
        switch kind {
        case .bullet: .bullet(indent: indent)
        case .ordered: .ordered(indent: indent)
        case .task: .task(indent: indent, checked: false)
        }
    }

    func indented(_ indent: Int) -> BlockAttr {
        switch self {
        case .bullet: .bullet(indent: indent)
        case .ordered: .ordered(indent: indent)
        case let .task(_, checked): .task(indent: indent, checked: checked)
        default: self
        }
    }
}

// Formatting commands; every storage change goes through shouldChangeText/didChangeText (one undo step, one save).
extension NotesTextView {
    /// Block of the caret's paragraph.
    var currentBlock: BlockAttr {
        block(of: (string as NSString).paragraphRange(for: NSRange(location: selectedRange().location, length: 0)))
    }

    /// An empty last paragraph has no characters, so its block is in the typing attributes.
    private func block(of paragraph: NSRange) -> BlockAttr {
        guard paragraph.length > 0, let textStorage else {
            return typingAttributes[.noteBlock] as? BlockAttr ?? .paragraph
        }
        let block = textStorage.attribute(.noteBlock, at: paragraph.location, effectiveRange: nil) as? BlockAttr
        return block ?? .paragraph
    }

    /// Selection: the whole range has the mark. Caret: the typing attributes have it.
    func isActive(_ mark: MarkFormat) -> Bool {
        let range = selectedRange()
        guard range.length > 0, let textStorage else { return typingAttributes[mark.key] as? Bool == true }
        var covered = true
        textStorage.enumerateAttribute(mark.key, in: range) { value, _, stop in
            guard value as? Bool != true else { return }
            covered = false
            stop.pointee = true
        }
        return covered
    }

    func toggleMark(_ mark: MarkFormat) {
        let active = isActive(mark)
        let range = selectedRange()
        guard range.length > 0, let textStorage else {
            return updateTypingAttributes { $0[mark.key] = active ? nil : true }
        }
        guard shouldChangeText(in: range, replacementString: nil) else { return }
        if active {
            textStorage.removeAttribute(mark.key, range: range)
        } else {
            textStorage.addAttribute(mark.key, value: true, range: range)
        }
        didChangeText()
    }

    func toggleHeading(_ level: Int) {
        toggleBlock(.heading(level)) { $0 == .heading(level) }
    }

    func toggleBlockquote() {
        toggleBlock(.quote) { $0 == .quote }
    }

    func toggleCodeBlock() {
        toggleBlock(.code(language: nil, group: nextCodeGroup())) {
            if case .code = $0 { true } else { false }
        }
    }

    /// Flat-list toggle: all selected paragraphs already `kind` become paragraphs; otherwise each becomes `kind` at
    /// its own indent (items already `kind` stay as they are, checkbox included).
    func toggleList(_ kind: ListFormat) {
        let paragraphs = selectedParagraphs()
        let all = paragraphs.allSatisfy { $0.block.listFormat == kind }
        setBlocks(paragraphs.map { range, block in
            if all { return (range, .paragraph) }
            return (range, block.listFormat == kind ? block : .list(kind, indent: block.listIndent ?? 0))
        })
    }

    // MARK: - Lists

    /// Tab: each selected list item one level deeper, at most one level below the item before it.
    func indentListItems() {
        shiftListItems { indent, previous in indent <= (previous ?? -1) ? 1 : 0 }
    }

    /// ⇧Tab: each selected list item one level up, never above level 0.
    func dedentListItems() {
        shiftListItems { indent, _ in indent > 0 ? -1 : 0 }
    }

    /// Shifts each selected list item by `shift(indent, previous item's indent)` levels, and the items nested under
    /// it (the deeper ones right after it) with it, as one edit.
    private func shiftListItems(_ shift: (Int, Int?) -> Int) {
        let string = self.string as NSString
        let span = string.paragraphRange(for: selectedRange())
        var previous = span.location > 0
            ? block(of: string.paragraphRange(for: NSRange(location: span.location - 1, length: 0))).listIndent : nil
        var parent: (indent: Int, shift: Int)?
        var changes: [(range: NSRange, block: BlockAttr)] = []
        for (range, block) in paragraphs(in: NSRange(location: span.location, length: string.length - span.location)) {
            let selected = range.location < NSMaxRange(span) || span.length == 0
            guard let indent = block.listIndent else {
                guard selected else { break }
                (previous, parent) = (nil, nil)
                continue
            }
            let levels: Int
            if selected {
                levels = shift(indent, previous)
                parent = (indent, levels)
            } else if let parent, indent > parent.indent {
                levels = parent.shift
            } else {
                break
            }
            previous = indent + levels
            if levels != 0 { changes.append((range, block.indented(indent + levels))) }
        }
        setBlocks(changes)
    }

    /// ⌃⌘↑: swaps the selected list items with the list item above; nothing at the top of the list.
    func moveListItemUp() {
        let string = self.string as NSString
        let span = string.paragraphRange(for: selectedRange())
        guard span.location > 0 else { return }
        swapListParagraphs(string.paragraphRange(for: NSRange(location: span.location - 1, length: 0)), span)
    }

    /// ⌃⌘↓: swaps the selected list items with the list item below; nothing at the bottom of the list.
    func moveListItemDown() {
        let string = self.string as NSString
        let span = string.paragraphRange(for: selectedRange())
        guard NSMaxRange(span) < string.length else { return }
        swapListParagraphs(span, string.paragraphRange(for: NSRange(location: NSMaxRange(span), length: 0)))
    }

    /// Swaps two adjacent runs of list items, as one edit, then re-clamps them and the rest of the list so each item is
    /// at most one level below the one before (a list's first at level 0); the selection moves with its run.
    /// ponytail: nested items don't travel with their parent (flat-list moves the subtree); add it if moving parents
    /// past children turns up.
    private func swapListParagraphs(_ upper: NSRange, _ lower: NSRange) {
        guard lower.length > 0, let textStorage,
              (paragraphs(in: upper) + paragraphs(in: lower)).allSatisfy({ $0.block.listFormat != nil })
        else { return }
        let string = self.string as NSString
        var range = NSUnionRange(upper, lower)
        while NSMaxRange(range) < string.length {
            let next = string.paragraphRange(for: NSRange(location: NSMaxRange(range), length: 0))
            guard block(of: next).listFormat != nil else { break }
            range = NSUnionRange(range, next)
        }
        let selection = selectedRange()
        let upperText = NSMutableAttributedString(attributedString: textStorage.attributedSubstring(from: upper))
        let lowerText = NSMutableAttributedString(attributedString: textStorage.attributedSubstring(from: lower))
        // The text's last paragraph has no newline: it takes the upper run's, which then ends the text.
        if contentEnd(of: NSMaxRange(lower) - 1) == NSMaxRange(lower) {
            let newline = NSRange(location: upperText.length - 1, length: 1)
            lowerText.append(upperText.attributedSubstring(from: newline))
            upperText.deleteCharacters(in: newline)
        }
        let shift = selection.location < lower.location ? lowerText.length : -upper.length
        lowerText.append(upperText)
        let rest = NSRange(location: NSMaxRange(lower), length: NSMaxRange(range) - NSMaxRange(lower))
        lowerText.append(textStorage.attributedSubstring(from: rest))
        var previous = upper.location > 0
            ? block(of: string.paragraphRange(for: NSRange(location: upper.location - 1, length: 0))).listIndent : nil
        (lowerText.string as NSString).enumerateSubstrings(
            in: NSRange(location: 0, length: lowerText.length), options: [.byParagraphs, .substringNotRequired]
        ) { _, _, paragraph, _ in
            guard let block = lowerText
                .attribute(.noteBlock, at: paragraph.location, effectiveRange: nil) as? BlockAttr,
                  let indent = block.listIndent
            else { return }
            let clamped = min(indent, (previous ?? -1) + 1)
            previous = clamped
            lowerText.addAttribute(.noteBlock, value: block.indented(clamped), range: paragraph)
        }
        guard shouldChangeText(in: range, replacementString: lowerText.string) else { return }
        textStorage.replaceCharacters(in: range, with: lowerText)
        didChangeText()
        setSelectedRange(NSRange(location: selection.location + shift, length: selection.length))
    }

    /// The paragraphs the selection touches.
    private func selectedParagraphs() -> [(range: NSRange, block: BlockAttr)] {
        paragraphs(in: (string as NSString).paragraphRange(for: selectedRange()))
    }

    /// The paragraphs in `range`; an empty range is the caret's empty last paragraph.
    private func paragraphs(in range: NSRange) -> [(range: NSRange, block: BlockAttr)] {
        guard range.length > 0 else { return [(range, block(of: range))] }
        var paragraphs: [(range: NSRange, block: BlockAttr)] = []
        (string as NSString).enumerateSubstrings(
            in: range, options: [.byParagraphs, .substringNotRequired]
        ) { _, _, paragraph, _ in
            paragraphs.append((paragraph, self.block(of: paragraph)))
        }
        return paragraphs
    }

    /// Sets each paragraph's block as one edit; the caret paragraph's new block also goes into the typing
    /// attributes (all an empty last paragraph has).
    private func setBlocks(_ changes: [(range: NSRange, block: BlockAttr)]) {
        guard let first = changes.first, let last = changes.last else { return }
        let span = NSUnionRange(first.range, last.range)
        if span.length > 0, let textStorage, shouldChangeText(in: span, replacementString: nil) {
            textStorage.beginEditing()
            for change in changes where change.range.length > 0 {
                textStorage.addAttribute(.noteBlock, value: change.block, range: change.range)
            }
            textStorage.endEditing()
            didChangeText()
        }
        let caret = (string as NSString).paragraphRange(for: NSRange(location: selectedRange().location, length: 0))
        guard let block = changes.first(where: { $0.range.location == caret.location })?.block else { return }
        updateTypingAttributes { $0[.noteBlock] = block }
    }

    /// Sets `block` on every paragraph the selection touches, or back to a paragraph when all already match.
    private func toggleBlock(_ block: BlockAttr, matches: (BlockAttr) -> Bool) {
        let paragraphs = (string as NSString).paragraphRange(for: selectedRange())
        var all = matches(currentBlock)
        if paragraphs.length > 0, let textStorage {
            textStorage.enumerateAttribute(.noteBlock, in: paragraphs) { value, _, _ in
                all = all && matches(value as? BlockAttr ?? .paragraph)
            }
        }
        setBlock(all ? .paragraph : block, in: paragraphs)
    }

    func setBlock(_ block: BlockAttr, in paragraphs: NSRange) {
        if paragraphs.length > 0, let textStorage, shouldChangeText(in: paragraphs, replacementString: nil) {
            textStorage.addAttribute(.noteBlock, value: block, range: paragraphs)
            didChangeText()
        }
        updateTypingAttributes { $0[.noteBlock] = block }
    }

    /// A fresh group so the new code block never merges with a neighbouring one.
    private func nextCodeGroup() -> Int {
        var group = 0
        guard let textStorage else { return group }
        let all = NSRange(location: 0, length: textStorage.length)
        textStorage.enumerateAttribute(.noteBlock, in: all) { value, _, _ in
            if case let .code(_, existing) = value as? BlockAttr { group = max(group, existing) }
        }
        return group + 1
    }

    /// Re-derives presentation for the typing attributes after a semantic change.
    func updateTypingAttributes(_ change: (inout [NSAttributedString.Key: Any]) -> Void) {
        var attributes = typingAttributes
        change(&attributes)
        let block = attributes[.noteBlock] as? BlockAttr ?? .paragraph
        typingAttributes = attributes.merging(Styler.attributes(block: block, inline: attributes, zoom: zoom)) { $1 }
        // The empty last paragraph's marker and placeholder are drawn from the typing attributes.
        needsDisplay = true
    }

    // MARK: - Markdown while typing

    /// The trigger space after a line-start prefix (`# `, `- `, `1. `, `[ ] `, `> `, ```` ``` ````) converts the
    /// paragraph and drops the prefix. Returns false when no rule applies.
    func applyInputRule() -> Bool {
        applyLineStartRule { inputRuleBlock($0) }
    }

    /// Enter after a line-start ```` ``` ```` or ```` ```lang ```` converts the paragraph to code like the space;
    /// after `---` the paragraph becomes a rule and the caret moves to a new paragraph below it.
    func applyEnterInputRule() -> Bool {
        applyLineStartRule { $0 == "---" ? .rule : $0.hasPrefix("```") ? inputRuleBlock($0) : nil }
    }

    private func applyLineStartRule(_ rule: (String) -> BlockAttr?) -> Bool {
        let caret = selectedRange()
        guard caret.length == 0, !hasMarkedText(), let textStorage else { return false }
        if case .code = currentBlock { return false }
        let paragraph = (string as NSString).paragraphRange(for: caret)
        let prefix = (string as NSString).substring(
            with: NSRange(location: paragraph.location, length: caret.location - paragraph.location)
        )
        guard let block = rule(prefix) else { return false }
        // A rule has no text of its own: what follows the caret starts a paragraph after it.
        let text = NSMutableAttributedString(
            string: block == .rule ? "\n" : "", attributes: typingAttributes(for: block)
        )
        let restBlock = block == .rule ? BlockAttr.paragraph : block
        let rest = NSMutableAttributedString(attributedString: textStorage.attributedSubstring(
            from: NSRange(location: caret.location, length: NSMaxRange(paragraph) - caret.location)
        ))
        rest.addAttribute(.noteBlock, value: restBlock, range: NSRange(location: 0, length: rest.length))
        text.append(rest)
        replace(paragraph, with: text, caret: paragraph.location + text.length - rest.length, block: restBlock)
        return true
    }

    private func inputRuleBlock(_ prefix: String) -> BlockAttr? {
        let indent = currentBlock.listIndent ?? 0
        switch prefix {
        case "#", "##", "###": return .heading(prefix.count)
        case "-", "*": return .bullet(indent: indent)
        case "[]", "[ ]": return .task(indent: indent, checked: false)
        case "[x]", "[X]": return .task(indent: indent, checked: true)
        case ">": return .quote
        default: break
        }
        if prefix.wholeMatch(of: /\d+\./) != nil { return .ordered(indent: indent) }
        guard let fence = prefix.wholeMatch(of: /```([a-z]+)?/) else { return nil }
        return .code(language: fence.1.map(String.init), group: nextCodeGroup())
    }

    // MARK: - Enter / Backspace

    /// Inserts a newline at `location` and gives the paragraph after it `next`, as one edit.
    func splitParagraph(at location: Int, next: BlockAttr) {
        guard let textStorage else { return }
        let paragraph = (string as NSString).paragraphRange(for: NSRange(location: location, length: 0))
        let tail = NSRange(location: location, length: NSMaxRange(paragraph) - location)
        let rest = NSMutableAttributedString(attributedString: textStorage.attributedSubstring(from: tail))
        rest.addAttribute(.noteBlock, value: next, range: NSRange(location: 0, length: rest.length))
        let text = NSMutableAttributedString(string: "\n", attributes: typingAttributes)
        text.append(rest)
        replace(tail, with: text, caret: location + 1, block: next)
    }

    /// ⇧↩/⌘↩ in a code block: a new paragraph after the block's last line.
    func exitCodeBlock() {
        let block = currentBlock
        var location = selectedRange().location
        while let textStorage {
            let after = NSMaxRange((string as NSString).paragraphRange(for: NSRange(location: location, length: 0)))
            guard after < textStorage.length,
                  textStorage.attribute(.noteBlock, at: after, effectiveRange: nil) as? BlockAttr == block
            else { break }
            location = after
        }
        splitParagraph(at: contentEnd(of: location), next: .paragraph)
    }

    var isCaretInEmptyParagraph: Bool {
        let caret = selectedRange()
        return caret.length == 0
            && contentEnd(of: caret.location) == (string as NSString).paragraphRange(for: caret).location
    }

    var isCaretAtParagraphStart: Bool {
        let caret = selectedRange()
        return caret.length == 0 && caret.location == (string as NSString).paragraphRange(for: caret).location
    }

    private func replace(_ range: NSRange, with text: NSAttributedString, caret: Int, block: BlockAttr) {
        guard let textStorage, shouldChangeText(in: range, replacementString: text.string) else { return }
        textStorage.replaceCharacters(in: range, with: text)
        didChangeText()
        setSelectedRange(NSRange(location: caret, length: 0))
        updateTypingAttributes { $0[.noteBlock] = block }
    }
}
