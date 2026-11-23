import AppKit
import HelmCore

/// A borderless glass card over the AI Chat window, with the window's shadow.
class ModelCardWindow: NSPanel {
    static let cornerRadius: CGFloat = 18

    init() {
        super.init(
            // Sized at the list's largest, so its constraints hold before the first frame is set.
            contentRect: NSRect(
                x: 0, y: 0, width: ModelPickerLayout.listWidth, height: ModelPickerLayout.listMaximumHeight
            ),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true
        )
        isFloatingPanel = true
        level = .modalPanel
        collectionBehavior = [.transient, .ignoresCycle, .canJoinAllApplications]
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        canHide = false
        title = "Model Picker"
    }

    static func glass(_ content: NSView) -> NSView {
        let glass = NSGlassEffectView()
        glass.cornerRadius = cornerRadius
        glass.contentView = content
        return glass
    }

    override var canBecomeMain: Bool { false }
}

/// The list card, which takes key so typing filters.
final class ModelListWindow: ModelCardWindow {
    var onResignKey: () -> Void = {}

    override var canBecomeKey: Bool { true }

    override func resignKey() {
        super.resignKey()
        onResignKey()
    }

    /// The caret is the text color, not the system accent color.
    override func fieldEditor(_ createFlag: Bool, for object: Any?) -> NSText? {
        let editor = super.fieldEditor(createFlag, for: object)
        (editor as? NSTextView)?.insertionPointColor = Tokens.textPrimary
        return editor
    }
}

/// One model of the list card: its provider's symbol, its title, and the provider's name at the right, with a rounded
/// fill while highlighted.
final class ModelRow: NSView {
    var onClick: () -> Void = {}
    var isHighlighted = false {
        didSet {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                layer?.backgroundColor = (isHighlighted ? Tokens.selection15 : .clear).cgColor
            }
            setAccessibilitySelected(isHighlighted)
        }
    }

    init(symbol: String, title: String, provider: String, label: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        let icon = SymbolImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .regular))
        icon.contentTintColor = Tokens.textSecondary
        let titleText = NSAttributedString(string: title, attributes: Tokens.secondaryText)
        let titleLabel = NSTextField(labelWithAttributedString: titleText)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let right = NSMutableParagraphStyle()
        right.alignment = .right
        let providerLabel = NSTextField(labelWithAttributedString: NSAttributedString(
            string: provider, attributes: Tokens.secondaryText.merging([.paragraphStyle: right]) { $1 }
        ))
        for view in [icon, titleLabel, providerLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        // The row starts 8 in from the card. A label's anchors sit where its text starts and ends, so the symbol is
        // centered 24 in, the title's first glyph starts 40 in, and the provider's name ends 17 from the right.
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32 - titleText.inkOffset),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            providerLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 12),
            providerLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8.5),
            providerLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.menuItem)
        setAccessibilityLabel(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The labels would take the click otherwise.
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        onClick()
    }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}

/// The detail card: the model's symbol large, its title, and what runs it and where, 12 in from each side.
final class ModelDetailView: NSView {
    private let icon = SymbolImageView()
    private let title = NSTextField(labelWithString: "")
    private let text = NSTextField(wrappingLabelWithString: "")
    private(set) var height: CGFloat = 0

    init() {
        super.init(frame: .zero)
        icon.contentTintColor = Tokens.textPrimary
        title.font = Tokens.inter(size: 13, weight: 600)
        title.textColor = Tokens.textPrimary
        title.lineBreakMode = .byTruncatingTail
        text.font = Tokens.inter(size: 12, weight: 400)
        text.textColor = Tokens.textSecondary
        text.preferredMaxLayoutWidth = Self.labelWidth
        text.setAccessibilityIdentifier("helm.ai.modelPicker.card")
        for view in [icon, title, text] { addSubview(view) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }

    /// Labels pad their text 2 at each side, so they start 10 in and run 180 wide for 12 in from each edge.
    private static let labelWidth: CGFloat = ModelPickerLayout.detailWidth - 20

    /// Lays out `symbol` (none for an empty list), `title`, and `text`, and sets `height` to fit them.
    func show(symbol: String?, title titleText: String, text description: String) {
        icon.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 40, weight: .regular))
        icon.isHidden = icon.image == nil
        // The glyph starts 15 down. A 40-point symbol's image pads its glyph 5 at the left, 4 above, and 3 below.
        var capTop: CGFloat = 15
        if let image = icon.image {
            icon.frame = NSRect(origin: NSPoint(x: 7, y: capTop - 4), size: image.size)
            capTop = icon.frame.maxY - 3 + 14
        }
        title.stringValue = titleText
        // The labels' caps start 3 under their tops at 13 points and 2.5 at 12; a 13-point cap is 10 tall.
        title.frame = NSRect(x: 10, y: capTop - 3, width: Self.labelWidth, height: title.intrinsicContentSize.height)
        text.stringValue = description
        let textHeight = text.fittingSize.height
        text.frame = NSRect(x: 10, y: capTop + 10 + 10 - 2.5, width: Self.labelWidth, height: textHeight)
        height = (text.frame.maxY + 12).rounded(.up)
    }
}

extension NSAttributedString {
    /// How far the first glyph's ink starts right of where the text starts, so a label can be placed by its glyphs.
    var inkOffset: CGFloat {
        CTLineGetImageBounds(CTLineCreateWithAttributedString(self), nil).minX
    }
}
