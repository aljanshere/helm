import AppKit
import HelmCore

/// Quick AI inside the launcher: a header with the chat's title and model, then the chat with its input bar. It
/// fills the whole panel, so the launcher's search bar and footer hide under it. The chat itself is AI Chat's: this
/// screen only lends it a pane, so the chat is saved, listed in AI Chat, and can move to the window mid-reply.
final class QuickAIScreen: NSViewController, PushedScreen, PanelShowObserver {
    static let command = CommandID("helm.quick-ai")
    private static let headerHeight: CGFloat = 52

    let navigationTitle = "Quick AI"
    let icon = IconRef.tile(symbol: "sparkles", group: .aiChat)
    let chat: AIChatWindowController
    let pane = ChatPaneController(style: .launcher)
    var onBack: () -> Void = {}
    var onOpenInWindow: () -> Void = {}
    private let titleLabel = NSTextField(labelWithString: ChatThread.untitled)
    private let modelLabel = NSTextField(labelWithString: "")

    init(chat: AIChatWindowController) {
        self.chat = chat
        super.init(nibName: nil, bundle: nil)
        // Set before the view loads, because the chat names itself as soon as the pane is attached.
        pane.onChatShown = { [unowned self] title, model in
            titleLabel.stringValue = title
            modelLabel.stringValue = model
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        let content = NSView()
        let back = headerButton("chevron.left", label: "Back", toolTip: "Esc to go back", id: "helm.back",
                                action: #selector(backPressed))
        let open = headerButton("arrow.up.forward.square", label: "Open in AI Chat", toolTip: "Open in AI Chat (⌘O)",
                                id: "helm.ai.openInWindow", action: #selector(openPressed))
        open.image = open.image?.withSymbolConfiguration(.init(pointSize: 18, weight: .regular))
        open.contentTintColor = Tokens.textPrimary
        titleLabel.font = Tokens.inter(size: 13, weight: 400)
        titleLabel.textColor = Tokens.textPrimary
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.setAccessibilityIdentifier("helm.ai.title")
        modelLabel.font = Tokens.inter(size: 11, weight: 400)
        modelLabel.textColor = Tokens.textSecondary
        modelLabel.lineBreakMode = .byTruncatingTail
        modelLabel.setAccessibilityIdentifier("helm.ai.model")
        let titles = NSStackView(views: [titleLabel, modelLabel])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 1
        addChild(pane)
        for subview in [back, titles, open, pane.view] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            back.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Tokens.headerPadding),
            back.centerYAnchor.constraint(equalTo: content.topAnchor, constant: Self.headerHeight / 2),
            titles.leadingAnchor.constraint(equalTo: back.trailingAnchor, constant: 12),
            titles.trailingAnchor.constraint(lessThanOrEqualTo: open.leadingAnchor, constant: -12),
            titles.centerYAnchor.constraint(equalTo: back.centerYAnchor),
            open.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Tokens.headerPadding),
            open.centerYAnchor.constraint(equalTo: back.centerYAnchor),
            pane.view.topAnchor.constraint(equalTo: content.topAnchor, constant: Self.headerHeight),
            pane.view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            pane.view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            pane.view.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        view = content
    }

    private func headerButton(
        _ symbol: String, label: String, toolTip: String, id: String, action: Selector
    ) -> NSButton {
        let button = HoverButton(
            image: NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage(),
            target: self, action: action
        )
        button.isBordered = false
        button.contentTintColor = Tokens.textSecondary
        button.toolTip = toolTip
        button.setAccessibilityIdentifier(id)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 20),
            button.heightAnchor.constraint(equalToConstant: 20)
        ])
        return button
    }

    /// The AI Chat window may have taken the chat while the launcher was hidden.
    func panelWillShow() {
        chat.attach(pane)
    }

    /// AppKit calls this as the screen pops and as the launcher hides.
    override func viewDidDisappear() {
        super.viewDidDisappear()
        chat.detach(pane)
        chat.log.notice("ai.quick_ai.left")
    }

    func focus() {
        view.window?.makeFirstResponder(pane.input)
    }

    @objc private func backPressed() {
        onBack()
    }

    @objc private func openPressed() {
        onOpenInWindow()
    }
}
