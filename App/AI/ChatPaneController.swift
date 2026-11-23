import AppKit
import HelmCore

/// The chat: its transcript, the Helm mark while it has no messages, and the input bar. The bar grows with its text
/// up to six lines in the window and four in the launcher.
final class ChatPaneController: NSViewController {
    /// The window puts + inside the input bar. The launcher puts round + and ⌘ buttons on either side of it.
    enum Style {
        case window, launcher

        var inputMaxHeight: CGFloat { self == .window ? 132 : 96 }
    }

    static let inputBarBottom: CGFloat = 8
    private static let inputMinHeight: CGFloat = 36
    private static let inputFont = Tokens.inter(size: 13, weight: 400)

    let style: Style
    let transcript: ChatTranscriptView
    let input = ChatInput()
    let toast = ToastPill()
    var onPlus: () -> Void = {}
    var onActions: () -> Void = {}
    /// The shown chat's title and model, for a header that names them.
    var onChatShown: (_ title: String, _ model: String) -> Void = { _, _ in }
    private let emptyMark = SymbolImageView()
    private let placeholder = PlaceholderLabel("Ask anything…")
    private let inputScroll = NSScrollView()
    private lazy var inputHeight = inputScroll.heightAnchor.constraint(
        equalToConstant: Self.inputMinHeight - 2 * Tokens.focusRingWidth
    )

    var showsEmptyState = true {
        didSet { emptyMark.isHidden = !showsEmptyState }
    }

    init(style: Style = .window) {
        self.style = style
        transcript = ChatTranscriptView()
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        let content = NSView()
        let bar = style == .window ? makeInputBar() : makeLauncherBar()
        emptyMark.image = NSImage(systemSymbolName: "helm", accessibilityDescription: nil)
        emptyMark.imageScaling = .scaleProportionallyUpOrDown
        emptyMark.contentTintColor = Tokens.textTertiary
        // The window's mark is a faint watermark, about 10% white over the chat.
        emptyMark.alphaValue = style == .window ? 0.25 : 0.5
        let markSize: CGFloat = style == .window ? 60 : 56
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
            emptyMark.widthAnchor.constraint(equalToConstant: markSize),
            emptyMark.heightAnchor.constraint(equalToConstant: markSize),
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.inputBarBottom),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Self.inputBarBottom),
            bar.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -Self.inputBarBottom),
            toast.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -Tokens.footerInset)
        ])
        view = content
    }

    /// A glass pill, as the toolbar's buttons, with + inside it, bottom-aligned so the pill grows upward.
    private func makeInputBar() -> NSView {
        let plus = button(
            "plus", label: "Actions", toolTip: "Actions (⌘K)", id: "helm.ai.plus", action: #selector(plusPressed)
        )
        // Draws the glyph 14 points wide.
        plus.image = plus.image?.withSymbolConfiguration(.init(pointSize: 17, weight: .regular))
        plus.contentTintColor = Tokens.textPrimary
        configureInput()
        let pill = NSView()
        let glass = NSGlassEffectView()
        glass.cornerRadius = Self.inputMinHeight / 2
        glass.contentView = pill
        glass.setAccessibilityIdentifier("helm.ai.inputBar")
        pill.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            pill.topAnchor.constraint(equalTo: glass.topAnchor),
            pill.bottomAnchor.constraint(equalTo: glass.bottomAnchor),
            pill.leadingAnchor.constraint(equalTo: glass.leadingAnchor),
            pill.trailingAnchor.constraint(equalTo: glass.trailingAnchor)
        ])
        for subview in [plus, inputScroll, placeholder] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            pill.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            plus.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 10),
            plus.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -9),
            inputScroll.leadingAnchor.constraint(equalTo: plus.trailingAnchor, constant: 8),
            inputScroll.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -16),
            inputScroll.topAnchor.constraint(equalTo: pill.topAnchor, constant: Tokens.focusRingWidth),
            inputScroll.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -Tokens.focusRingWidth),
            inputHeight,
            placeholder.leadingAnchor.constraint(equalTo: inputScroll.leadingAnchor),
            placeholder.centerYAnchor.constraint(equalTo: plus.centerYAnchor)
        ])
        return glass
    }

    /// A round + (New Chat), the input pill, and a round ⌘ (actions), bottom-aligned so the pill grows upward.
    /// All three are edged pills, and focus does not change them.
    private func makeLauncherBar() -> NSView {
        let row = NSView()
        // The point sizes draw both glyphs 15 points wide.
        let plus = roundButton(
            button("plus", label: "New Chat", toolTip: "New Chat", id: "helm.ai.plus", action: #selector(plusPressed),
                   size: Self.inputMinHeight),
            pointSize: 18
        )
        let actions = roundButton(
            button("command", label: "Actions", toolTip: "Actions (⌘K)", id: "helm.ai.actions",
                   action: #selector(actionsPressed), size: Self.inputMinHeight),
            pointSize: 16
        )
        configureInput()
        let pill = ControlFill(radius: Self.inputMinHeight / 2)
        pill.setAccessibilityIdentifier("helm.ai.inputBar")
        for subview in [inputScroll, placeholder] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            pill.addSubview(subview)
        }
        for subview in [plus, pill, actions] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            inputScroll.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 16),
            inputScroll.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -16),
            // `inputHeight` leaves room for the window bar's focus ring; the same inset keeps this pill 36 points tall.
            inputScroll.topAnchor.constraint(equalTo: pill.topAnchor, constant: Tokens.focusRingWidth),
            inputScroll.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -Tokens.focusRingWidth),
            inputHeight,
            placeholder.leadingAnchor.constraint(equalTo: inputScroll.leadingAnchor),
            placeholder.bottomAnchor.constraint(equalTo: inputScroll.bottomAnchor, constant: -9),
            plus.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            plus.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            pill.leadingAnchor.constraint(equalTo: plus.trailingAnchor, constant: 8),
            pill.trailingAnchor.constraint(equalTo: actions.leadingAnchor, constant: -8),
            pill.topAnchor.constraint(equalTo: row.topAnchor),
            pill.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            actions.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            actions.bottomAnchor.constraint(equalTo: row.bottomAnchor)
        ])
        return row
    }

    /// A 36-point filled circle that is all button, with a 15-point glyph in `textPrimary`.
    private func roundButton(_ button: NSButton, pointSize: CGFloat) -> NSView {
        button.image = button.image?.withSymbolConfiguration(.init(pointSize: pointSize, weight: .medium))
        button.contentTintColor = Tokens.textPrimary
        let fill = ControlFill(radius: Self.inputMinHeight / 2)
        fill.addSubview(button)
        NSLayoutConstraint.activate([
            button.topAnchor.constraint(equalTo: fill.topAnchor),
            button.bottomAnchor.constraint(equalTo: fill.bottomAnchor),
            button.leadingAnchor.constraint(equalTo: fill.leadingAnchor),
            button.trailingAnchor.constraint(equalTo: fill.trailingAnchor)
        ])
        return fill
    }

    private func button(
        _ symbol: String, label: String, toolTip: String, id: String, action: Selector, size: CGFloat = 18
    ) -> NSButton {
        let button = HoverButton(
            image: NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage(),
            target: self, action: action
        )
        button.isBordered = false
        button.contentTintColor = Tokens.textSecondary
        button.toolTip = toolTip
        button.setAccessibilityIdentifier(id)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: size),
            button.heightAnchor.constraint(equalToConstant: size)
        ])
        return button
    }

    private func configureInput() {
        input.isRichText = false
        input.font = Self.inputFont
        input.textColor = Tokens.textPrimary
        input.insertionPointColor = Tokens.textPrimary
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
        let height = min(max(textHeight, Self.inputMinHeight), style.inputMaxHeight) - 2 * Tokens.focusRingWidth
        if inputHeight.constant != height { inputHeight.constant = height }
    }

    @objc private func plusPressed() {
        onPlus()
    }

    @objc private func actionsPressed() {
        onActions()
    }
}

/// The chat's control look: a field's `selection5` fill inside a 1-point `separator` edge, which focus does not change,
/// unlike a `FieldBox`.
private final class ControlFill: NSView {
    init(radius: CGFloat) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Tokens.selection5.cgColor
        layer?.borderColor = Tokens.separator.cgColor
        layer?.borderWidth = 1
    }
}

/// Reads the chat's shortcuts in the launcher, where no chat window catches them first.
final class ChatInput: NSTextView {
    var onKeys: (KeyCombo) -> Bool = { _ in false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard !hasMarkedText(), onKeys(KeyCombo(event: event)) else { return super.performKeyEquivalent(with: event) }
        return true
    }
}
