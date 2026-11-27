import AppKit

/// The find bar over the editor (kit.ts `SearchHighlight` + FindReplaceBar.tsx): literal matches ignoring case and
/// diacritics, one of them active, replace one or all.
@MainActor @Observable
final class FindController {
    // ponytail: one notes window, so one find bar, like EditorState.shared.
    static let shared = FindController()

    private(set) var isVisible = false
    private(set) var term = ""
    var replacement = ""
    private(set) var matches: [NSRange] = []
    private(set) var activeIndex: Int?
    var isReplaceOpen = false
    /// The editor searched; `NotesEditor` sets it.
    @ObservationIgnored weak var textView: NotesTextView?
    /// The bar's fields while it is shown.
    @ObservationIgnored weak var findField: NSTextField?
    @ObservationIgnored weak var replaceField: NSTextField?

    /// "N/M", or "0/0" without matches.
    var counter: String {
        matches.isEmpty ? "0/0" : "\((activeIndex ?? 0) + 1)/\(matches.count)"
    }

    /// While a field of the bar has focus the bar handles Escape, not the keymap (keymap.ts `FIND_BAR_SELECTOR`).
    var hasFocus: Bool {
        findField?.currentEditor() != nil || replaceField?.currentEditor() != nil
    }

    /// Non-overlapping matches of `term`, widened to whole grapheme clusters ("e" finds a decomposed "é" whole).
    static func matches(of term: String, in string: String) -> [NSRange] {
        let string = string as NSString
        var matches: [NSRange] = []
        var start = 0
        while true {
            let found = string.range(
                of: term, options: [.caseInsensitive, .diacriticInsensitive],
                range: NSRange(location: start, length: string.length - start)
            )
            guard found.location != NSNotFound, found.length > 0 else { return matches }
            let match = string.rangeOfComposedCharacterSequences(for: found)
            matches.append(match)
            start = NSMaxRange(match)
        }
    }

    /// ⌘F (commands.ts `toggleFind`): open, seeded with the selection; from the find field, close; from anywhere
    /// else, focus the find field again, reseeded with a non-empty selection.
    func toggle() {
        let selection = selectedText
        guard isVisible else {
            isVisible = true
            if term.isEmpty, !selection.isEmpty { update(selection) }
            return focusFindField()
        }
        if findField?.currentEditor() != nil { return close() }
        if !selection.isEmpty { update(selection) }
        focusFindField()
    }

    /// A field still in the window, such as the fading bar's that SwiftUI keeps on a quick reopen, never moves to a
    /// window again, so opening focuses it here; a new field focuses itself when it moves to the window.
    private func focusFindField() {
        findField?.stringValue = term
        findField?.selectText(nil)
    }

    /// Clears the term, replacement and highlights, closes the replace row and gives the editor focus back.
    func close() {
        isVisible = false
        isReplaceOpen = false
        replacement = ""
        update("")
        textView?.window?.makeFirstResponder(textView)
    }

    /// SearchHighlight `setSearch`: the same term keeps the active match, a new one starts at the first.
    func update(_ term: String) {
        let index = term == self.term ? activeIndex ?? 0 : 0
        self.term = term
        recompute(keeping: index)
        scrollToActive()
    }

    /// The text changed under the bar.
    func refresh() {
        guard isVisible else { return }
        recompute(keeping: activeIndex ?? 0)
    }

    func next() {
        step(1)
    }

    func previous() {
        step(-1)
    }

    /// The match after it becomes active, as in SearchHighlight.
    func replaceCurrent() {
        guard let activeIndex, let textView else { return }
        replace([matches[activeIndex]], in: textView)
    }

    func replaceAll() {
        guard let textView else { return }
        replace(matches.reversed(), in: textView)
    }

    /// Wraps around; the active match is selected.
    private func step(_ delta: Int) {
        guard !matches.isEmpty else { return }
        let index = ((activeIndex ?? 0) + delta + matches.count) % matches.count
        activeIndex = index
        textView?.setFindHighlights(matches, active: index)
        textView?.setSelectedRange(matches[index])
        scrollToActive()
    }

    /// Back to front so the earlier ranges stay valid; one undo step. Folds over the ranges open first.
    private func replace(_ ranges: [NSRange], in textView: NotesTextView) {
        textView.updateFolds(revealing: ranges)
        textView.breakUndoCoalescing()
        for range in ranges {
            textView.insertText(replacement, replacementRange: range)
        }
        textView.breakUndoCoalescing()
        recompute(keeping: activeIndex ?? 0)
        scrollToActive()
    }

    private func recompute(keeping index: Int) {
        matches = Self.matches(of: term, in: textView?.string ?? "")
        activeIndex = matches.isEmpty ? nil : min(index, matches.count - 1)
        textView?.setFindHighlights(matches, active: activeIndex)
    }

    private func scrollToActive() {
        guard let activeIndex else { return }
        textView?.updateFolds(revealing: [matches[activeIndex]])
        textView?.scrollRangeToVisible(matches[activeIndex])
    }

    /// The selection on one line, like ProseMirror's `textBetween(from, to, "")`.
    private var selectedText: String {
        guard let textView else { return "" }
        return (textView.string as NSString).substring(with: textView.selectedRange())
            .replacingOccurrences(of: "\n", with: "")
    }
}

extension NotesTextView {
    /// Find matches as TextKit 2 rendering attributes: drawn over the text, never stored, saved or undone.
    func setFindHighlights(_ ranges: [NSRange], active: Int?) {
        guard let textLayoutManager, let content = textLayoutManager.textContentManager else { return }
        let document = content.documentRange
        textLayoutManager.removeRenderingAttribute(.backgroundColor, for: document)
        let accent = NSColor(Theme.accent)
        for (index, range) in ranges.enumerated() {
            guard let start = content.location(document.location, offsetBy: range.location),
                  let end = content.location(start, offsetBy: range.length),
                  let textRange = NSTextRange(location: start, end: end)
            else { continue }
            textLayoutManager.addRenderingAttribute(
                .backgroundColor, value: accent.withAlphaComponent(index == active ? 0.55 : 0.25), for: textRange
            )
        }
    }
}
