import AppKit
import HelmCore

/// The chat: its transcript, the Helm mark while it has no messages, and the input bar. The bar grows with its text
/// up to six lines in the window and four in the launcher.
final class ChatPaneController: NSViewController {
    /// The window puts + inside the input bar. The launcher puts round + and ⌘ buttons on either side of it.
    enum Style {
        case window, launcher

        var barInset: CGFloat { self == .window ? 12 : 8 }
        var inputMaxHeight: CGFloat { self == .window ? 132 : 96 }
    }

    static let inputBarBottom = Style.window.barInset
    private static let inputMinHeight: CGFloat = 36
    private static let inputFont = Tokens.inter(size: 14, weight: 400)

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
        transcript = ChatTranscriptView(groupsTools: style == .launcher)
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
            bar.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: style.barInset),
            bar.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -style.barInset),
            bar.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -style.barInset),
            toast.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: bar.topAnchor, constant: -Tokens.footerInset)
        ])
        view = content
    }

    /// The bar keeps its pill shape but draws as a `FieldBox`, so it shares the fields' fill, edge, and focus ring.
    private func makeInputBar() -> NSView {
        let row = NSView()
        let plus = button(
            "plus", label: "Actions", toolTip: "Actions (⌘K)", id: "helm.ai.plus", action: #selector(plusPressed)
        )
        configureInput()
        for subview in [plus, inputScroll, placeholder] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(subview)
        }
        // FieldBox insets the row by `fieldPadding` at the sides and the ring width at the top and bottom.
        NSLayoutConstraint.activate([
            plus.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 12 - Tokens.fieldPadding),
            plus.bottomAnchor.constraint(equalTo: row.bottomAnchor, constant: -9 + Tokens.focusRingWidth),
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

    /// A round + (New Chat), the input pill, and a round ⌘ (actions), bottom-aligned so the pill grows upward.
    private func makeLauncherBar() -> NSView {
        let row = NSView()
        let plus = FieldBox(
            button("plus", label: "New Chat", toolTip: "New Chat", id: "helm.ai.plus", action: #selector(plusPressed)),
            height: Self.inputMinHeight, radius: Self.inputMinHeight / 2
        )
        let actions = FieldBox(
            button("command", label: "Actions", toolTip: "Actions (⌘K)", id: "helm.ai.actions",
                   action: #selector(actionsPressed)),
            height: Self.inputMinHeight, radius: Self.inputMinHeight / 2
        )
        configureInput()
        let field = NSView()
        for subview in [inputScroll, placeholder] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            field.addSubview(subview)
        }
        let pill = FieldBox(field, height: nil, radius: Self.inputMinHeight / 2)
        pill.setAccessibilityIdentifier("helm.ai.inputBar")
        for subview in [plus, pill, actions] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            inputScroll.leadingAnchor.constraint(equalTo: field.leadingAnchor, constant: 16 - Tokens.fieldPadding),
            inputScroll.trailingAnchor.constraint(equalTo: field.trailingAnchor, constant: -16 + Tokens.fieldPadding),
            inputScroll.topAnchor.constraint(equalTo: field.topAnchor),
            inputScroll.bottomAnchor.constraint(equalTo: field.bottomAnchor),
            inputHeight,
            placeholder.leadingAnchor.constraint(equalTo: inputScroll.leadingAnchor),
            placeholder.bottomAnchor.constraint(equalTo: inputScroll.bottomAnchor, constant: -9),
            plus.widthAnchor.constraint(equalToConstant: Self.inputMinHeight),
            plus.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            plus.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            pill.leadingAnchor.constraint(equalTo: plus.trailingAnchor, constant: 8),
            pill.trailingAnchor.constraint(equalTo: actions.leadingAnchor, constant: -8),
            pill.topAnchor.constraint(equalTo: row.topAnchor),
            pill.bottomAnchor.constraint(equalTo: row.bottomAnchor),
            actions.widthAnchor.constraint(equalToConstant: Self.inputMinHeight),
            actions.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            actions.bottomAnchor.constraint(equalTo: row.bottomAnchor)
        ])
        return row
    }

    private func button(_ symbol: String, label: String, toolTip: String, id: String, action: Selector) -> NSButton {
        let button = NSButton(
            image: NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage(),
            target: self, action: action
        )
        button.isBordered = false
        button.contentTintColor = Tokens.textSecondary
        button.toolTip = toolTip
        button.setAccessibilityIdentifier(id)
        button.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 18),
            button.heightAnchor.constraint(equalToConstant: 18)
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

/// Reads the chat's shortcuts in the launcher, where no chat window catches them first.
final class ChatInput: NSTextView {
    var onKeys: (KeyCombo) -> Bool = { _ in false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard !hasMarkedText(), onKeys(KeyCombo(event: event)) else { return super.performKeyEquivalent(with: event) }
        return true
    }
}
