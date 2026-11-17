import AppKit

final class FooterPills: NSView {
    private let title = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        title.setAccessibilityIdentifier("helm.footer.primary")
        let action = NSStackView(views: [title, Keycap("↵")])
        let buttonInset = Tokens.pillPadding + Tokens.buttonPadding
        action.spacing = Tokens.buttonTitlePadding * 2
        action.edgeInsets = NSEdgeInsets(
            top: 0, left: buttonInset + Tokens.buttonTitlePadding, bottom: 0, right: buttonInset
        )
        let glass = NSGlassEffectView()
        glass.cornerRadius = Tokens.pillHeight / 2
        glass.contentView = action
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
            title.attributedStringValue = NSAttributedString(string: primaryTitle ?? "", attributes: Tokens.actionText)
            isHidden = primaryTitle == nil
        }
    }
}

private final class Keycap: NSView {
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
        NSLayoutConstraint.activate([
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
