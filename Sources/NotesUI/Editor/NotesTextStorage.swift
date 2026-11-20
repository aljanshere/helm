import AppKit
import NotesCore

/// Plain backing store; every edit re-derives presentation for the edited paragraphs from semantic attributes.
final class NotesTextStorage: NSTextStorage {
    private let backing = NSMutableAttributedString()
    var zoom = Zoom.default
    private var unstyled: NSRange?
    private var isRestyling = false
    /// Span edited since `takeEditedRange()`, as its start and its distance from the end: later edits elsewhere
    /// shift neither, so the union of several edits stays exact.
    private var pendingEdit: (start: Int, tail: Int)?
    private var counts: (numbers: [Int: Int], open: [Int])?

    /// `BlockLayoutFragment.orderedCounts` of the current text, recomputed only after an edit.
    var orderedCounts: (numbers: [Int: Int], open: [Int]) {
        if let counts { return counts }
        let computed = BlockLayoutFragment.orderedCounts(in: self)
        counts = computed
        return computed
    }

    var orderedNumbers: [Int: Int] { orderedCounts.numbers }

    override var string: String { backing.string }

    override func attributes(at location: Int, effectiveRange range: NSRangePointer?) -> [NSAttributedString.Key: Any] {
        backing.attributes(at: location, effectiveRange: range)
    }

    override func replaceCharacters(in range: NSRange, with str: String) {
        beginEditing()
        backing.replaceCharacters(in: range, with: str)
        edited(.editedCharacters, range: range, changeInLength: (str as NSString).length - range.length)
        endEditing()
    }

    override func setAttributes(_ attrs: [NSAttributedString.Key: Any]?, range: NSRange) {
        beginEditing()
        backing.setAttributes(attrs, range: range)
        edited(.editedAttributes, range: range, changeInLength: 0)
        endEditing()
    }

    override func processEditing() {
        counts = nil
        if !isRestyling {
            unstyled = editedRange
            pendingEdit = (
                min(pendingEdit?.start ?? .max, editedRange.location),
                min(pendingEdit?.tail ?? .max, length - NSMaxRange(editedRange))
            )
        }
        super.processEditing()
    }

    /// The span edited since the last call, as one range; nil if nothing was.
    func takeEditedRange() -> NSRange? {
        defer { pendingEdit = nil }
        return pendingEdit.map { NSRange(location: $0.start, length: length - $0.tail - $0.start) }
    }

    /// Restyling inside a character edit widens it, and TextKit 2 then moves the caret to the end of the widened
    /// range; so the edited paragraphs are restyled after the edit, as their own attribute-only edit.
    override func endEditing() {
        super.endEditing()
        guard !isRestyling, let range = unstyled else { return }
        unstyled = nil
        isRestyling = true
        beginEditing()
        Styler.restyle(self, in: range, zoom: zoom)
        endEditing()
        isRestyling = false
    }
}
