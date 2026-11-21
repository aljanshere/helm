import AppKit
import HelmCore
import NotesUI

final class FooterPills: NSView {
    private let title = NSTextField(labelWithString: "")
    private let primaryCaps = NSStackView(views: Keycap.caps(for: ShortcutTable.keys(for: .primaryAction)))
    private let primaryButton: PillButton
    private let actionsButton: PillButton

    init() {
        // A long app name in "Paste to <app>" truncates here, so the ↵ keycap stays whole.
        title.widthAnchor.constraint(lessThanOrEqualToConstant: 280).isActive = true
        let actions = NSTextField(
            labelWithAttributedString: NSAttributedString(string: "Actions", attributes: Tokens.actionText)
        )
        primaryButton = Self.button([title, primaryCaps])
        actionsButton = Self.button([actions] + Keycap.caps(for: ShortcutTable.keys(for: .toggleActionPanel)))
        super.init(frame: .zero)
        title.setAccessibilityIdentifier("helm.footer.primary")
        actions.setAccessibilityIdentifier("helm.footer.actions")
        actionsButton.setAccessibilityLabel("Actions")
        primaryCaps.spacing = Keycap.gap
        primaryButton.onClick = { [unowned self] in onPrimary() }
        actionsButton.onClick = { [unowned self] in onActions() }
        let content = NSStackView(views: [primaryButton, actionsButton])
        content.spacing = 0
        content.edgeInsets = NSEdgeInsets(
            top: 0, left: Tokens.pillPadding, bottom: 0, right: Tokens.pillPadding
        )
        let glass = NSGlassEffectView()
        glass.cornerRadius = Tokens.pillHeight / 2
        glass.contentView = content
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)
        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(equalToConstant: Tokens.pillHeight),
            widthAnchor.constraint(greaterThanOrEqualToConstant: Tokens.pillHeight)
        ])
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var onPrimary: () -> Void = {}
    var onActions: () -> Void = {}

    var primaryTitle: String? {
        didSet {
            // Most keystrokes keep an app selected, and resetting the same title relayouts the glass for nothing.
            guard primaryTitle != oldValue else { return }
            title.attributedStringValue = NSAttributedString(string: primaryTitle ?? "", attributes: Tokens.actionText)
            primaryButton.setAccessibilityLabel(primaryTitle)
            isHidden = primaryTitle == nil
        }
    }

    /// ↵ for a row's primary action, ⌘↵ for a form's submit.
    var primaryKeys = ShortcutTable.keys(for: .primaryAction) {
        didSet {
            guard primaryKeys != oldValue else { return }
            primaryCaps.setViews(Keycap.caps(for: primaryKeys), in: .leading)
        }
    }

    func clearHover() {
        primaryButton.clearHover()
        actionsButton.clearHover()
    }

    private static func button(_ views: [NSView]) -> PillButton {
        let stack = NSStackView(views: views)
        stack.spacing = Keycap.gap
        stack.setCustomSpacing(Tokens.buttonTitlePadding * 2, after: views[0])
        stack.edgeInsets = NSEdgeInsets(
            top: 0, left: Tokens.buttonPadding + Tokens.buttonTitlePadding, bottom: 0, right: Tokens.buttonPadding
        )
        return PillButton(content: stack)
    }
}

/// A button inside a footer pill, 28 high and fully rounded. Being an `NSControl` keeps a press on it from moving the
/// panel.
private final class PillButton: NSControl {
    static let height = Tokens.pillHeight - Tokens.pillPadding * 2

    var onClick: () -> Void = {}
    var onHover: (Bool) -> Void = { _ in }
    private var isPressed = false {
        didSet { needsDisplay = true }
    }
    private(set) var isHovered = false {
        didSet {
            guard isHovered != oldValue else { return }
            needsDisplay = true
            onHover(isHovered)
        }
    }

    init(content: NSView) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Self.height / 2
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(equalToConstant: Self.height),
            widthAnchor.constraint(greaterThanOrEqualToConstant: Self.height)
        ])
        // The panel never activates Helm, so the area has to track while another app is active.
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self
        ))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    override var wantsUpdateLayer: Bool { true }

    /// The fill switches in one frame, with no fade.
    override func updateLayer() {
        layer?.backgroundColor = isPressed ? Tokens.selection10.cgColor : isHovered ? Tokens.selection5.cgColor : nil
    }

    /// Only a real move hovers: a panel that opens under a resting pointer sends an enter event, which must not.
    override func mouseMoved(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    /// A panel that hides under the pointer gets no exit event, so it clears the hover itself.
    func clearHover() {
        isHovered = false
    }

    /// A control with no cell lists no children, which would hide labels such as `helm.footer.actions`.
    override func accessibilityChildren() -> [Any]? {
        NSAccessibility.unignoredChildren(from: subviews)
    }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The whole pill takes the press, not the label under the pointer.
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
    }

    /// Runs on release inside, as a button does. The later clicks of a double click run nothing, because the first one
    /// may already have changed the screen and its action.
    override func mouseUp(with event: NSEvent) {
        defer { isPressed = false }
        guard isPressed, event.clickCount < 2, bounds.contains(convert(event.locationInWindow, from: nil)) else {
            return
        }
        onClick()
    }
}

final class ScreenPill: NSView {
    private let icon = SymbolImageView()
    private let title = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        icon.imageScaling = .scaleProportionallyUpOrDown
        title.setAccessibilityIdentifier("helm.footer.screen")
        let content = NSStackView(views: [icon, title])
        content.spacing = Tokens.buttonTitlePadding * 2
        content.edgeInsets = NSEdgeInsets(
            top: 0, left: Tokens.pillPadding + Tokens.buttonPadding, bottom: 0,
            right: Tokens.pillPadding + Tokens.buttonPadding
        )
        let glass = NSGlassEffectView()
        glass.cornerRadius = Tokens.pillHeight / 2
        glass.contentView = content
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(equalToConstant: Tokens.pillHeight)
        ])
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(_ screen: any PushedScreen) {
        title.attributedStringValue = NSAttributedString(string: screen.navigationTitle, attributes: Tokens.actionText)
        switch screen.icon {
        case .symbol(let name): icon.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        case .file(let url): icon.image = NSWorkspace.shared.icon(forFile: url.path)
        case .tile(let symbol, let group): icon.image = TileIcon.image(symbol: symbol, group: group)
        }
    }
}

/// The round pill at the root's bottom left. Its button opens the About menu and names it in a tooltip.
final class AboutPill: NSView {
    var onClick: () -> Void = {}
    private let button: PillButton
    private let tooltip = FooterTooltip(title: "About Menu", keys: ShortcutTable.keys(for: .toggleAboutMenu))

    init() {
        let icon = NSImageView(
            image: NSImage(systemSymbolName: "helm", accessibilityDescription: nil) ?? NSImage()
        )
        icon.contentTintColor = Tokens.textSecondary
        icon.imageAlignment = .alignCenter
        button = PillButton(content: icon)
        super.init(frame: .zero)
        button.setAccessibilityIdentifier("helm.footer.about")
        button.setAccessibilityLabel("About Menu")
        button.onClick = { [unowned self] in onClick() }
        button.onHover = { [unowned self] in $0 ? tooltip.show(over: button) : tooltip.hide() }
        let content = NSStackView(views: [button])
        content.edgeInsets = NSEdgeInsets(
            top: 0, left: Tokens.pillPadding, bottom: 0, right: Tokens.pillPadding
        )
        let glass = NSGlassEffectView()
        glass.cornerRadius = Tokens.pillHeight / 2
        glass.contentView = content
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: PillButton.height),
            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            heightAnchor.constraint(equalToConstant: Tokens.pillHeight),
            widthAnchor.constraint(equalToConstant: Tokens.pillHeight)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func clearHover() {
        button.clearHover()
        tooltip.hide()
    }
}

/// A label with keycaps above a footer button, in a child window of the launcher so it can reach past the panel's edge.
/// It shows 266 ms after the first pointer move on the button and fades in over 150 ms on the default curve, fitted to
/// 60 fps recordings of the reference.
@MainActor
private final class FooterTooltip {
    private static let delay: TimeInterval = 0.266
    private static let fadeIn: TimeInterval = 0.15
    private static let gap: CGFloat = 2

    private let window: NSPanel
    private let size: NSSize
    private var pending: DispatchWorkItem?

    init(title: String, keys: KeyCombo) {
        var text = Tokens.actionText
        text[.font] = Tokens.inter(size: 11, weight: 400)
        let label = NSTextField(labelWithAttributedString: NSAttributedString(string: title, attributes: text))
        let caps = Keycap.caps(for: keys)
        caps.forEach { $0.isFilled = true }
        let content = NSStackView(views: [label] + caps)
        content.spacing = Keycap.gap
        content.setCustomSpacing(8, after: label)
        // 30 high with the 18-point keycaps centered.
        content.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 6, right: 5)
        size = content.fittingSize
        window = NSPanel(
            contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: true
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.ignoresMouseEvents = true
        window.animationBehavior = .none
        window.contentView = PanelSurface(cornerRadius: 10, content: content, popover: true)
    }

    func show(over button: NSView) {
        hide()
        let work = DispatchWorkItem { [weak self, weak button] in
            guard let self, let button, let parent = button.window else { return }
            present(over: button.convert(button.bounds, to: nil), in: parent)
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.delay, execute: work)
    }

    func hide() {
        pending?.cancel()
        pending = nil
        guard window.isVisible else { return }
        window.parent?.removeChildWindow(window)
        window.orderOut(nil)
    }

    /// Centered over the button, its bottom `gap` above the pill, which reaches `pillPadding` above the button.
    private func present(over buttonRect: NSRect, in parent: NSWindow) {
        let anchor = parent.convertToScreen(buttonRect)
        window.setFrame(NSRect(
            x: (anchor.midX - size.width / 2).rounded(.down), y: anchor.maxY + Tokens.pillPadding + Self.gap,
            width: size.width, height: size.height
        ), display: true)
        window.alphaValue = 0
        parent.addChildWindow(window, ordered: .above)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeIn
            context.timingFunction = CAMediaTimingFunction(name: .default)
            window.animator().alphaValue = 1
        }
    }
}

final class Keycap: NSView {
    /// Between two keycaps of one shortcut in the footer and its tooltip, a 20-point pitch as measured.
    static let gap: CGFloat = 2
    static let glyphs = [
        "ctrl": "⌃", "opt": "⌥", "shift": "⇧", "cmd": "⌘", "return": "↵", "esc": "⎋", "tab": "⇥", "space": "␣",
        "delete": "⌫", "up": "↑", "down": "↓", "left": "←", "right": "→"
    ]

    static func caps(for keys: KeyCombo) -> [Keycap] {
        keys.description.split(separator: "+").map { Keycap(glyphs[String($0)] ?? $0.uppercased()) }
    }

    private let label: NSTextField

    init(_ key: String) {
        label = NSTextField(labelWithAttributedString: NSAttributedString(string: key, attributes: Tokens.keycapText))
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 4
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        addSubview(label)
        let snug = widthAnchor.constraint(equalToConstant: 18)
        snug.priority = .defaultLow
        NSLayoutConstraint.activate([
            snug,
            heightAnchor.constraint(equalToConstant: 18),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 18),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 4)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A tooltip's keycaps are filled, have no border, and draw their glyph in the primary text color.
    var isFilled = false {
        didSet {
            var text = Tokens.keycapText
            text[.foregroundColor] = isFilled ? Tokens.textPrimary : Tokens.textSecondary
            label.attributedStringValue = NSAttributedString(string: label.stringValue, attributes: text)
            needsDisplay = true
        }
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.borderWidth = isFilled ? 0 : 1
        layer?.borderColor = Tokens.border.cgColor
        layer?.backgroundColor = isFilled ? Tokens.selection10.cgColor : nil
    }
}
