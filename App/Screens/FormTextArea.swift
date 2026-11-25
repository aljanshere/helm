import AppKit
import NotesUI

/// A form field of several lines for text that may be code, so macOS never swaps its quotes, dashes, or words.
final class FormTextArea: NSScrollView {
    let textView = NSTextView(usingTextLayoutManager: true)

    init(text: String, height: CGFloat) {
        super.init(frame: .zero)
        textView.string = text
        textView.isRichText = false
        textView.allowsUndo = true
        textView.font = Tokens.inter(size: 13, weight: 400)
        textView.insertionPointColor = Tokens.textPrimary
        Theme.applySelectionAccent(to: textView)
        // With the box's 2-point edge inset, the first line starts where a one-line field's text does.
        textView.textContainerInset = NSSize(width: 0, height: 7)
        textView.textContainer?.lineFragmentPadding = 0
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        documentView = textView
        hasVerticalScroller = true
        autohidesScrollers = true
        drawsBackground = false
        textView.drawsBackground = false
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
