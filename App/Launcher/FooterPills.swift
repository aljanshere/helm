import AppKit
import HelmCore
import os

final class FooterPills: NSView {
    private let title = NSTextField(labelWithString: "")
    private let primaryCaps = NSStackView(views: Keycap.caps(for: ShortcutTable.keys(for: .primaryAction)))
    private let primaryButton: PillButton

    init() {
        // A long app name in "Paste to <app>" truncates here, so the ↵ keycap stays whole.
        title.widthAnchor.constraint(lessThanOrEqualToConstant: 280).isActive = true
        let actions = NSTextField(
            labelWithAttributedString: NSAttributedString(string: "Actions", attributes: Tokens.actionText)
        )
        primaryButton = Self.button([title, primaryCaps])
        let actionsButton = Self.button([actions] + Keycap.caps(for: ShortcutTable.keys(for: .toggleActionPanel)))
        super.init(frame: .zero)
        title.setAccessibilityIdentifier("helm.footer.primary")
        actions.setAccessibilityIdentifier("helm.footer.actions")
        actionsButton.setAccessibilityLabel("Actions")
        primaryCaps.spacing = Tokens.buttonTitlePadding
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

    private static func button(_ views: [NSView]) -> PillButton {
        let stack = NSStackView(views: views)
        stack.spacing = Tokens.buttonTitlePadding
        stack.setCustomSpacing(Tokens.buttonTitlePadding * 2, after: views[0])
        stack.edgeInsets = NSEdgeInsets(
            top: 0, left: Tokens.buttonPadding + Tokens.buttonTitlePadding, bottom: 0, right: Tokens.buttonPadding
        )
        return PillButton(content: stack)
    }
}

/// Half of the footer pill. Being an `NSControl` keeps a press on it from moving the panel.
private final class PillButton: NSControl {
    var onClick: () -> Void = {}
    private var isPressed = false

    init(content: NSView) {
        super.init(frame: .zero)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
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
        case .swatch(let color): icon.image = ContentIcon.swatch(color)
        case .thumbnail(let url): icon.image = NSImage(contentsOf: url)
        case .window(let command): icon.image = WindowIcon.image(command)
        }
    }
}

final class AboutPill: NSView {
    private let aboutMenu = AboutMenu.make()
    private let log = Logger(subsystem: "com.aljan.helm", category: "panel")

    init() {
        super.init(frame: .zero)
        let button = NSButton(image: NSImage(systemSymbolName: "helm", accessibilityDescription: "Helm") ?? NSImage(),
                              target: nil, action: nil)
        button.target = self
        button.action = #selector(showMenu)
        button.isBordered = false
        button.contentTintColor = Tokens.textSecondary
        button.setAccessibilityIdentifier("helm.footer.about")
        let glass = NSGlassEffectView()
        glass.cornerRadius = Tokens.pillHeight / 2
        glass.contentView = button
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)
        NSLayoutConstraint.activate([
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

    @objc func showMenu() {
        // The point is the menu's top-left corner, so the menu opens above the pill.
        let top = bounds.maxY + Tokens.pillPadding + aboutMenu.size.height
        let items = aboutMenu.items.filter { !$0.isHidden }.map(\.title).joined(separator: ",")
        log.notice("about_menu.shown items=\(items, privacy: .public)")
        let chosen = aboutMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: top), in: self)
        log.notice("about_menu.closed chosen=\(chosen)")
    }
}

final class Keycap: NSView {
    static let glyphs = [
        "ctrl": "⌃", "opt": "⌥", "shift": "⇧", "cmd": "⌘", "return": "↵", "esc": "⎋", "tab": "⇥", "space": "␣",
        "delete": "⌫", "up": "↑", "down": "↓", "left": "←", "right": "→"
    ]

    static func caps(for keys: KeyCombo) -> [Keycap] {
        keys.description.split(separator: "+").map { Keycap(glyphs[String($0)] ?? $0.uppercased()) }
    }

    init(_ key: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 4
        layer?.borderWidth = 1
        let label = NSTextField(
            labelWithAttributedString: NSAttributedString(string: key, attributes: Tokens.keycapText)
        )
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

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.borderColor = Tokens.border.cgColor
    }
}
