import AppKit
import HelmCore
import os

final class FooterPills: NSView {
    private let title = NSTextField(labelWithString: "")
    private let primaryCaps = NSStackView(views: Keycap.caps(for: ShortcutTable.keys(for: .primaryAction)))

    init() {
        super.init(frame: .zero)
        title.setAccessibilityIdentifier("helm.footer.primary")
        // A long app name in "Paste to <app>" truncates here, so the ↵ keycap stays whole.
        title.widthAnchor.constraint(lessThanOrEqualToConstant: 280).isActive = true
        let actions = NSTextField(
            labelWithAttributedString: NSAttributedString(string: "Actions", attributes: Tokens.actionText)
        )
        actions.setAccessibilityIdentifier("helm.footer.actions")
        primaryCaps.spacing = Tokens.buttonTitlePadding
        let primaryButton = Self.button([title, primaryCaps])
        let actionsButton = Self.button([actions] + Keycap.caps(for: ShortcutTable.keys(for: .toggleActionPanel)))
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

    var primaryTitle: String? {
        didSet {
            // Most keystrokes keep an app selected, and resetting the same title relayouts the glass for nothing.
            guard primaryTitle != oldValue else { return }
            title.attributedStringValue = NSAttributedString(string: primaryTitle ?? "", attributes: Tokens.actionText)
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

    private static func button(_ views: [NSView]) -> NSStackView {
        let button = NSStackView(views: views)
        button.spacing = Tokens.buttonTitlePadding
        button.setCustomSpacing(Tokens.buttonTitlePadding * 2, after: views[0])
        button.edgeInsets = NSEdgeInsets(
            top: 0, left: Tokens.buttonPadding + Tokens.buttonTitlePadding, bottom: 0, right: Tokens.buttonPadding
        )
        return button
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
