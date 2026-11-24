import AppKit
import HelmCore

/// The model picker: two glass cards under the Model button. The list card holds a search field over every configured
/// provider's models under the provider's name, the first provider's with none; the detail card beside it describes
/// the highlighted model, and the info button shows or hides it. ↑ and ↓ move from the field, ↵ or a click picks, Esc
/// clears the search and then closes, and a click outside both cards only closes them.
final class ModelPickerController: NSResponder, NSTextFieldDelegate {
    private enum Phase: Equatable {
        case closed, open
        /// `fade` tells this fade-out from a later one, so a fade a show took back never hides the cards.
        case closing(fade: Int)
    }

    private static let fadeInDuration: TimeInterval = 0.07
    private static let fadeOutDuration: TimeInterval = 0.12

    var onPick: (AIModelChoice) -> Void = { _ in }
    var onClose: () -> Void = {}
    private let list = ModelListWindow()
    private let detail = ModelCardWindow()
    private let field = InputField()
    private let info = HoverButton()
    private let rows = FlippedView()
    private let scroll = NSScrollView()
    private let card = ModelDetailView()
    private let empty = NSTextField(labelWithString: "")
    private var rowViews: [ModelRow] = []
    private var listHeight: CGFloat = 0
    private var providers: [AIProviderConfig] = []
    private var model = PickerModel<AIModelChoice>(options: [], selected: nil)
    private weak var box: NSView?
    private var phase = Phase.closed
    private var fades = 0
    private var clickMonitor: Any?

    override init() {
        super.init()
        list.contentView = makeList()
        detail.contentView = ModelCardWindow.glass(card)
        list.onResignKey = { [unowned self] in close(returningKey: false) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Opens the cards under `box`, the Model button's box, with the search focused and `current` highlighted.
    func show(providers: [AIProviderConfig], current: AIModelChoice?, below box: NSView) {
        guard let parent = box.window, phase != .open else { return }
        let reopens = phase != .closed
        self.box = box
        self.providers = providers
        model = PickerModel(options: providers.enumerated().flatMap { group, provider in
            provider.models.map { name in
                let choice = AIModelChoice(providerID: provider.id, model: name)
                return PickerOption(value: choice, title: Self.title(of: choice, in: providers), group: group)
            }
        }, selected: current)
        field.stringValue = ""
        reload()
        phase = .open
        for window in [list, detail] {
            window.ignoresMouseEvents = false
            if !reopens { window.alphaValue = 0 }
        }
        attach(list, to: parent)
        list.makeKey()
        list.makeFirstResponder(field)
        if info.state == .on { attach(detail, to: parent) }
        fadeIn()
        clickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [unowned self] event in
            guard event.window !== list, event.window !== detail else { return event }
            close(returningKey: true)
            return nil
        }
    }

    /// Returns key to the AI Chat window when closed by key, pick, or a click in Helm, not when another app took it.
    func close(returningKey: Bool) {
        guard phase == .open else { return }
        fades += 1
        let fade = fades
        phase = .closing(fade: fade)
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        for window in [list, detail] { window.ignoresMouseEvents = true }
        if returningKey { list.parent?.makeKeyAndOrderFront(nil) }
        onClose()
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return orderOut() }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeOutDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for window in [list, detail] { window.animator().alphaValue = 0 }
        } completionHandler: {
            // AppKit runs the completion on the main thread. It holds the picker, so a window that closed and freed
            // its controller still orders the cards out.
            MainActor.assumeIsolated {
                guard self.phase == .closing(fade: fade) else { return }
                self.orderOut()
            }
        }
    }

    private func attach(_ window: NSWindow, to parent: NSWindow) {
        if window.parent !== parent { parent.addChildWindow(window, ordered: .above) }
        window.orderFront(nil)
    }

    private func orderOut() {
        phase = .closed
        for window in [list, detail] {
            window.parent?.removeChildWindow(window)
            window.orderOut(nil)
        }
    }

    private func fadeIn() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            for window in [list, detail] { window.alphaValue = 1 }
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeInDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for window in [list, detail] { window.animator().alphaValue = 1 }
        }
    }

    /// Lays out the shown options under their providers' names, then the detail card, then both cards' frames.
    private func reload() {
        rows.subviews.forEach { $0.removeFromSuperview() }
        rowViews = []
        let layout = ModelPickerLayout.items(groups: model.shown.map(\.group))
        let width = ModelPickerLayout.listWidth
        for item in layout.items {
            switch item {
            case .separator(let top):
                let line = FadedSeparator()
                line.frame = NSRect(x: 0, y: top + ModelPickerLayout.padding, width: width, height: 1)
                rows.addSubview(line)
            case .header(let group, let top):
                let text = NSAttributedString(string: providers[group].name, attributes: [
                    .font: Tokens.inter(size: 11, weight: 600), .foregroundColor: Tokens.textSecondary
                ])
                let header = NSTextField(labelWithAttributedString: text)
                // An 11-point label's caps start 2.5 under its top and its text 2 in, so the caps sit 15 down and the
                // first glyph 16 in. Its intrinsic width cuts off the last letter, so it takes the row's width.
                header.frame = NSRect(
                    x: 14 - text.inkOffset, y: top + 12.5,
                    width: width - 28, height: header.intrinsicContentSize.height
                )
                rows.addSubview(header)
            case .row(let index, let top):
                let row = makeRow(model.shown[index])
                row.onClick = { [unowned self] in
                    model.highlight(index)
                    pickHighlighted()
                }
                row.frame = NSRect(
                    x: ModelPickerLayout.padding, y: top,
                    width: width - 2 * ModelPickerLayout.padding, height: ModelPickerLayout.rowHeight
                )
                rows.addSubview(row)
                rowViews.append(row)
            }
        }
        let hasModels = !model.options.isEmpty
        empty.attributedStringValue = NSAttributedString(
            string: hasModels ? "No Matching Models" : "No Models", attributes: Tokens.secondaryText
        )
        empty.isHidden = !rowViews.isEmpty
        let height = rowViews.isEmpty ? 2 * ModelPickerLayout.padding + ModelPickerLayout.rowHeight : layout.height
        rows.frame = NSRect(x: 0, y: 0, width: width, height: height)
        listHeight = min(ModelPickerLayout.searchHeight + 1 + height, ModelPickerLayout.listMaximumHeight)
        showHighlight(scrolling: true)
    }

    private func makeRow(_ option: PickerOption<AIModelChoice>) -> ModelRow {
        let provider = providers[option.group]
        let isDefault = provider.kind == .claudeCode && option.value.model == AIProviderConfig.claudeCodeDefaultModel
        return ModelRow(
            symbol: Self.symbol(for: provider.kind), title: isDefault ? "Default" : option.value.model,
            provider: provider.name, label: option.title
        )
    }

    private func showHighlight(scrolling: Bool) {
        for (index, row) in rowViews.enumerated() { row.isHighlighted = index == model.highlighted }
        showCard()
        // The list card takes its new height before it scrolls, so the highlight lands inside it.
        place()
        guard scrolling, let index = model.highlighted else { return }
        list.contentView?.layoutSubtreeIfNeeded()
        rows.scrollToVisible(rowViews[index].frame.insetBy(dx: 0, dy: -ModelPickerLayout.padding))
    }

    private func showCard() {
        guard let choice = model.highlightedValue,
              let provider = providers.first(where: { $0.id == choice.providerID }) else {
            let hasModels = !model.options.isEmpty
            card.show(
                symbol: nil, title: hasModels ? "No Matching Models" : "No Models",
                text: hasModels ? "Try another search." : "Add a provider and its models in Settings, AI."
            )
            return
        }
        card.show(
            symbol: Self.symbol(for: provider.kind), title: Self.title(of: choice, in: providers),
            text: Self.description(of: choice, in: provider)
        )
    }

    private func place() {
        guard let box, let parent = box.window, let screen = parent.screen else { return }
        let cards = ModelPickerLayout.cards(
            below: parent.convertToScreen(box.convert(box.bounds, to: nil)), listHeight: listHeight,
            detailHeight: card.height, visible: screen.visibleFrame
        )
        list.setFrame(cards.list, display: true)
        detail.setFrame(cards.detail, display: true)
    }

    @objc private func toggleDetail() {
        showInfoState()
        guard phase == .open, let parent = list.parent else { return }
        guard info.state == .on else {
            parent.removeChildWindow(detail)
            return detail.orderOut(nil)
        }
        detail.alphaValue = 1
        attach(detail, to: parent)
    }

    private func showInfoState() {
        info.contentTintColor = info.state == .on ? Tokens.textPrimary : Tokens.textSecondary
        info.toolTip = info.state == .on ? "Hide Details" : "Show Details"
        info.setAccessibilityLabel(info.toolTip)
    }

    private func pickHighlighted() {
        guard let choice = model.highlightedValue else { return }
        close(returningKey: true)
        onPick(choice)
    }

    func controlTextDidChange(_ notification: Notification) {
        model.setQuery(field.stringValue)
        reload()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        switch selector {
        case #selector(NSResponder.moveUp(_:)): move(by: -1)
        case #selector(NSResponder.moveDown(_:)): move(by: 1)
        case #selector(NSResponder.insertNewline(_:)): pickHighlighted()
        case #selector(NSResponder.cancelOperation(_:)):
            guard model.clearQuery() else {
                close(returningKey: true)
                return true
            }
            field.stringValue = ""
            reload()
        default: return false
        }
        return true
    }

    private func move(by offset: Int) {
        model.move(by: offset)
        showHighlight(scrolling: true)
    }

    /// Only a real pointer move highlights the row under it; rows that scroll or open under a still pointer do not.
    override func mouseMoved(with event: NSEvent) {
        guard event.window === list, phase == .open, let hit = list.contentView?.hitTest(event.locationInWindow),
              let index = rowViews.firstIndex(where: { $0 === hit }), index != model.highlighted else { return }
        model.highlight(index)
        showHighlight(scrolling: false)
    }
}

extension ModelPickerController {
    /// Claude Code's default model passes no `--model`, so it shows as the provider alone.
    static func title(of choice: AIModelChoice, in providers: [AIProviderConfig]) -> String {
        let provider = providers.first { $0.id == choice.providerID }
        let name = provider?.name ?? choice.providerID
        let isDefault = provider?.kind == .claudeCode && choice.model == AIProviderConfig.claudeCodeDefaultModel
        return isDefault ? name : "\(name) · \(choice.model)"
    }

    /// Helm has no provider logos, so each kind has a symbol.
    static func symbol(for kind: AIProviderConfig.Kind) -> String {
        switch kind {
        case .claudeCode: "terminal"
        case .anthropic, .openAICompatible: "cpu"
        }
    }

    private static func description(of choice: AIModelChoice, in provider: AIProviderConfig) -> String {
        switch provider.kind {
        case .claudeCode:
            choice.model == AIProviderConfig.claudeCodeDefaultModel
                ? "Runs the claude CLI on this Mac with your Claude Code model, in the chat's working folder."
                : "Runs the claude CLI on this Mac with --model \(choice.model), in the chat's working folder."
        case .anthropic: "\(choice.model) through the Anthropic Messages API at \(provider.baseURL)."
        case .openAICompatible: "\(choice.model) through the OpenAI-compatible API at \(provider.baseURL)."
        }
    }
}

extension ModelPickerController {
    private func configureSearch() {
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.font = Tokens.inter(size: 13, weight: 400)
        field.textColor = Tokens.textPrimary
        field.placeholderAttributedString = NSAttributedString(string: "Search…", attributes: [
            .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textPlaceholder
        ])
        field.delegate = self
        field.setAccessibilityIdentifier("helm.ai.modelPicker.search")
        info.image = NSImage(systemSymbolName: "info.circle", accessibilityDescription: "Details")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .regular))
        info.isBordered = false
        info.imagePosition = .imageOnly
        // A `.toggle` button ignores the tint while off, so the hover could not light it.
        info.setButtonType(.pushOnPushOff)
        info.state = .on
        info.refusesFirstResponder = true
        info.target = self
        info.action = #selector(toggleDetail)
        info.setAccessibilityIdentifier("helm.ai.modelPicker.info")
        showInfoState()
    }

    func makeList() -> NSView {
        configureSearch()
        let content = NSView()
        let hairline = NSBox()
        hairline.boxType = .custom
        hairline.borderWidth = 0
        hairline.fillColor = Tokens.separator
        scroll.documentView = rows
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.verticalScrollElasticity = .none
        scroll.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self
        ))
        rows.setAccessibilityElement(true)
        rows.setAccessibilityRole(.menu)
        rows.setAccessibilityIdentifier("helm.ai.modelPicker")
        for view in [field, info, hairline, scroll, empty] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        // The info symbol's image pads its 14-point glyph 1 at the right, so the glyph ends 13 from the edge. The
        // button is 2 points wider on each side than its image, so its round hover fill shows around the glyph.
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            field.trailingAnchor.constraint(equalTo: info.leadingAnchor, constant: -6),
            field.centerYAnchor.constraint(equalTo: content.topAnchor, constant: 19),
            info.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            info.centerYAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            info.widthAnchor.constraint(equalToConstant: 20),
            info.heightAnchor.constraint(equalToConstant: 20),
            hairline.topAnchor.constraint(equalTo: content.topAnchor, constant: ModelPickerLayout.searchHeight),
            hairline.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 1),
            scroll.topAnchor.constraint(equalTo: hairline.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            empty.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            empty.centerYAnchor.constraint(
                equalTo: hairline.bottomAnchor, constant: ModelPickerLayout.padding + ModelPickerLayout.rowHeight / 2
            )
        ])
        return ModelCardWindow.glass(content)
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
