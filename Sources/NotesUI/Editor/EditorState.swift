import AppKit
import NotesCore

/// The editor as the bottom bar sees it: counts of the live text and the caret's formatting. `NotesEditor`'s
/// coordinator refreshes both on load and edit, the formatting alone on selection and typing-attribute changes.
@MainActor @Observable
final class EditorState {
    // ponytail: one notes window, so one shared state; pass an instance through NotesEditor if a second window appears.
    static let shared = EditorState()

    private(set) var characterCount = 0
    private(set) var wordCount = 0
    private(set) var activeMarks: Set<MarkFormat> = []
    private(set) var isInLink = false
    private(set) var currentBlock = BlockAttr.paragraph
    /// The editor the bottom bar's commands run on.
    @ObservationIgnored private(set) weak var textView: NotesTextView?

    /// The formatting, and only the count the counter shows; the other goes stale until the counter switches to it.
    func update(_ textView: NotesTextView, defaults: UserDefaults = .standard) {
        updateFormatting(textView)
        switch defaults.string(forKey: BottomBar.counterModeKey).flatMap(CounterMode.init) ?? .characters {
        case .characters: characterCount = Format.countCharacters(textView.string)
        case .words: wordCount = Format.countWords(textView.string)
        }
    }

    func updateFormatting(_ textView: NotesTextView) {
        self.textView = textView
        activeMarks = Set(MarkFormat.allCases.filter(textView.isActive))
        let selection = textView.selectedRange()
        isInLink = selection.length > 0
            ? isLinked(selection, in: textView)
            : textView.typingAttributes[.noteLink] != nil
        currentBlock = textView.currentBlock
    }

    /// The whole selection is linked.
    private func isLinked(_ selection: NSRange, in textView: NotesTextView) -> Bool {
        var linked = true
        textView.textStorage?.enumerateAttribute(.noteLink, in: selection) { value, _, stop in
            guard value == nil else { return }
            linked = false
            stop.pointee = true
        }
        return linked
    }
}
