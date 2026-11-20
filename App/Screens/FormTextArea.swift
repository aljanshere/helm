import AppKit

/// A form field of several lines for text that may be code, so macOS never swaps its quotes, dashes, or words.
final class FormTextArea: NSScrollView {
    private static let height: CGFloat = 120

    let textView = NSTextView(usingTextLayoutManager: true)

    init(text: String) {
        super.init(frame: .zero)
        textView.string = text
        textView.isRichText = false
        textView.allowsUndo = true
        textView.font = Tokens.inter(size: 13, weight: 400)
        textView.textContainerInset = NSSize(width: 2, height: 4)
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
        heightAnchor.constraint(equalToConstant: Self.height).isActive = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
