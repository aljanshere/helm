import AppKit
import HelmCore

final class FooterPills: NSView {
    private let title = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        title.setAccessibilityIdentifier("helm.footer.primary")
        let actions = NSTextField(
            labelWithAttributedString: NSAttributedString(string: "Actions", attributes: Tokens.actionText)
        )
        actions.setAccessibilityIdentifier("helm.footer.actions")
        let primaryButton = Self.button([title, Keycap("↵")])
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

final class Keycap: NSView {
    private static let glyphs = [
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
