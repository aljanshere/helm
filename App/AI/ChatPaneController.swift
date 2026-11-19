import AppKit

/// The chat: its transcript, the Helm mark while it has no messages, and the input bar. The bar grows with its text
/// up to six lines.
final class ChatPaneController: NSViewController {
    static let inputBarBottom: CGFloat = 12
    private static let inputMinHeight: CGFloat = 36
    private static let inputMaxHeight: CGFloat = 132
    private static let inputFont = Tokens.inter(size: 14, weight: 400)

    let transcript = ChatTranscriptView()
    let input = NSTextView()
    let toast = ToastPill()
    var onPlus: () -> Void = {}
    private let emptyMark = SymbolImageView()
    private let placeholder = PlaceholderLabel("Ask anything…")
    private let inputScroll = NSScrollView()
    private lazy var inputHeight = inputScroll.heightAnchor.constraint(
        equalToConstant: Self.inputMinHeight - 2 * Tokens.focusRingWidth
    )

    var showsEmptyState = true {
        didSet { emptyMark.isHidden = !showsEmptyState }
    }

    override func loadView() {
        let content = NSView()
        let bar = makeInputBar()
        emptyMark.image = NSImage(systemSymbolName: "helm", accessibilityDescription: nil)
        emptyMark.imageScaling = .scaleProportionallyUpOrDown
        emptyMark.contentTintColor = Tokens.textTertiary
        emptyMark.alphaValue = 0.5
        for subview in [transcript, emptyMark, bar, toast] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            transcript.topAnchor.constraint(equalTo: content.safeAreaLayoutGuide.topAnchor),
            transcript.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            transcript.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            transcript.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -8),
            emptyMark.centerXAnchor.constraint(equalTo: transcript.centerXAnchor),
            emptyMark.centerYAnchor.constraint(equalTo: transcript.centerYAnchor),
            emptyMark.widthAnchor.constraint(equalToConstant: 56),
            emptyMark.heightAnchor.constraint(equalToConstant: 56),
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
            bar.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -Self.inputBarBottom),
            toast.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -Tokens.footerInset)
        ])
        view = content
    }

    /// The bar keeps its pill shape but draws as a `FieldBox`, so it shares the fields' fill, edge, and focus ring.
    private func makeInputBar() -> NSView {
        let row = NSView()

        let plus = NSButton(
            image: NSImage(systemSymbolName: "plus", accessibilityDescription: "Actions") ?? NSImage(),
            target: self, action: #selector(plusPressed)
        )
        plus.isBordered = false
        plus.contentTintColor = Tokens.textSecondary
        plus.toolTip = "Actions (⌘K)"
        plus.setAccessibilityIdentifier("helm.ai.plus")
        configureInput()
        for subview in [plus, inputScroll, placeholder] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(subview)
        }
        // FieldBox insets the row by `fieldPadding` at the sides and the ring width at the top and bottom.
        NSLayoutConstraint.activate([
            plus.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 12 - Tokens.fieldPadding),
            plus.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -9 + Tokens.focusRingWidth),
            plus.widthAnchor.constraint(equalToConstant: 18),
            plus.heightAnchor.constraint(equalToConstant: 18),
            inputScroll.leadingAnchor.constraint(equalTo: plus.trailingAnchor, constant: 8),
            inputScroll.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -16 + Tokens.fieldPadding),
            inputScroll.topAnchor.constraint(equalTo: row.topAnchor),
            inputScroll.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            inputHeight,
            placeholder.leadingAnchor.constraint(equalTo: inputScroll.leadingAnchor),
            placeholder.centerYAnchor.constraint(equalTo: plus.centerYAnchor)
        ])
        let bar = FieldBox(row, height: nil, radius: Self.inputMinHeight / 2)
        bar.setAccessibilityIdentifier("helm.ai.inputBar")
        return bar
    }

    private func configureInput() {
        input.isRichText = false
        input.font = Self.inputFont
        input.textColor = Tokens.textPrimary
        input.drawsBackground = false
        input.textContainerInset = NSSize(width: 0, height: 8)
        input.textContainer?.lineFragmentPadding = 0
        input.isVerticallyResizable = true
        input.autoresizingMask = [.width]
        input.allowsUndo = true
        input.setAccessibilityIdentifier("helm.ai.input")
        NotificationCenter.default.addObserver(
            self, selector: #selector(inputChanged), name: NSText.didChangeNotification, object: input
        )
        inputScroll.documentView = input
        inputScroll.drawsBackground = false
        inputScroll.hasVerticalScroller = true
        inputScroll.autohidesScrollers = true
        inputScroll.scrollerStyle = .overlay

        placeholder.font = Self.inputFont
        placeholder.textColor = Tokens.textPlaceholder
    }

    func setInput(_ text: String) {
        input.string = text
        inputChanged()
    }

    @objc private func inputChanged() {
        placeholder.isHidden = !input.string.isEmpty
        guard let layout = input.layoutManager, let container = input.textContainer else { return }
        layout.ensureLayout(for: container)
        let textHeight = layout.usedRect(for: container).height + input.textContainerInset.height * 2
        let height = min(max(textHeight, Self.inputMinHeight), Self.inputMaxHeight) - 2 * Tokens.focusRingWidth
        if inputHeight.constant != height { inputHeight.constant = height }
    }

    @objc private func plusPressed() {
        onPlus()
    }
}
