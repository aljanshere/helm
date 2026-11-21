import AppKit
import NotesCore

/// Move List Item Up and Down: a list item moves past its neighbour at the same level, with the items nested under
/// each of them.
extension NotesTextView {
    /// ⌃⌘↑: moves the selected list items, with the items nested under them, above the previous item at their level
    /// and its nested items; nothing when no such item comes before them under the same parent.
    func moveListItemUp() {
        guard let (run, level) = selectedListRun(),
              let previous = siblingStart(before: run.location, level: level)
        else { return }
        swapListParagraphs(NSRange(location: previous, length: run.location - previous), run)
    }

    /// ⌃⌘↓: the same move below the next item at their level and its nested items.
    func moveListItemDown() {
        guard let (run, level) = selectedListRun(),
              let next = paragraph(at: NSMaxRange(run)), block(of: next).listIndent == level
        else { return }
        swapListParagraphs(run, NSRange(location: NSMaxRange(run), length: subtreeEnd(of: next, level: level)
            - NSMaxRange(run)))
    }

    /// The selected list items and every item nested under them, at the selection's shallowest level; nil unless the
    /// selection is all list items.
    private func selectedListRun() -> (run: NSRange, level: Int)? {
        let selected = selectedParagraphs()
        let indents = selected.compactMap(\.block.listIndent)
        guard indents.count == selected.count, let level = indents.min(), let first = selected.first,
              let last = selected.last
        else { return nil }
        var start = first.range
        while (block(of: start).listIndent ?? level) > level, let previous = paragraph(before: start.location),
              block(of: previous).listIndent != nil {
            start = previous
        }
        let end = subtreeEnd(of: last.range, level: level)
        return (NSRange(location: start.location, length: end - start.location), level)
    }

    /// Where the item at `level` that ends right before `location` starts, skipping its nested items.
    private func siblingStart(before location: Int, level: Int) -> Int? {
        var location = location
        while let previous = paragraph(before: location), let indent = block(of: previous).listIndent {
            guard indent > level else { return indent == level ? previous.location : nil }
            location = previous.location
        }
        return nil
    }

    /// The end of `item` and the items nested deeper than `level` right after it.
    private func subtreeEnd(of item: NSRange, level: Int) -> Int {
        var end = NSMaxRange(item)
        while let next = paragraph(at: end), let indent = block(of: next).listIndent, indent > level {
            end = NSMaxRange(next)
        }
        return end
    }

    private func paragraph(before location: Int) -> NSRange? {
        location > 0 ? (string as NSString).paragraphRange(for: NSRange(location: location - 1, length: 0)) : nil
    }

    private func paragraph(at location: Int) -> NSRange? {
        location < (string as NSString).length
            ? (string as NSString).paragraphRange(for: NSRange(location: location, length: 0)) : nil
    }

    /// Swaps two adjacent runs of list items that start at the same level, as one edit; the selection moves with its
    /// run. The edit runs to the end of the list, so the ordered items after the runs are renumbered too.
    private func swapListParagraphs(_ upper: NSRange, _ lower: NSRange) {
        guard let textStorage else { return }
        var range = NSUnionRange(upper, lower)
        while let next = paragraph(at: NSMaxRange(range)), block(of: next).listFormat != nil {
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
        guard shouldChangeText(in: range, replacementString: lowerText.string) else { return }
        textStorage.replaceCharacters(in: range, with: lowerText)
        didChangeText()
        setSelectedRange(NSRange(location: selection.location + shift, length: selection.length))
    }
}
