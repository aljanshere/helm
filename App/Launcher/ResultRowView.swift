import AppKit
import HelmCore

/// A 38-point root search row: icon, running dot, title, subtitle, and type label, over the hover and selection fill.
final class ResultRowView: NSTableRowView {
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("helm.resultRow")

    private let icon = SymbolImageView()
    private let runningDot = RunningDot()
    private let title = NSTextField(labelWithString: "")
    private let subtitle = NSTextField(labelWithString: "")
    private let typeLabel = NSTextField(labelWithString: "")
    private let fill = CALayer()
    private var iconURL: URL?
    private var isHovered = false

    init() {
        super.init(frame: .zero)
        identifier = Self.reuseIdentifier
        wantsLayer = true
        fill.cornerRadius = Tokens.rowRadius
        fill.cornerCurve = .continuous
        layer?.addSublayer(fill)
        icon.imageScaling = .scaleProportionallyUpOrDown
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        subtitle.setContentCompressionResistancePriority(.defaultLow - 1, for: .horizontal)
        for view in [icon, runningDot, title, subtitle, typeLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: Tokens.rowIconSize),
            icon.heightAnchor.constraint(equalToConstant: Tokens.rowIconSize),
            runningDot.centerXAnchor.constraint(equalTo: icon.centerXAnchor),
            runningDot.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 5),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: Tokens.rowIconGap),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            subtitle.leadingAnchor.constraint(equalTo: title.trailingAnchor, constant: Tokens.rowIconGap),
            subtitle.centerYAnchor.constraint(equalTo: centerYAnchor),
            typeLabel.leadingAnchor.constraint(greaterThanOrEqualTo: subtitle.trailingAnchor, constant: 16),
            typeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.rowPadding),
            typeLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ item: RootItem, index: Int, isRunning: Bool) {
        setAccessibilityIdentifier("helm.row.\(index)")
        title.attributedStringValue = NSAttributedString(string: item.title, attributes: Tokens.bodyText)
        subtitle.attributedStringValue = NSAttributedString(
            string: item.subtitle ?? "", attributes: Tokens.secondaryText
        )
        subtitle.isHidden = item.subtitle == nil
        typeLabel.attributedStringValue = NSAttributedString(
            string: item.kind.typeLabel, attributes: Tokens.secondaryText
        )
        runningDot.isHidden = !isRunning
        switch item.icon {
        case .file(let url):
            iconURL = url
            icon.image = IconCache.shared.icon(for: url) { [weak self] image in
                guard let self, iconURL == url else { return }
                icon.image = image
            }
        case .symbol(let name):
            iconURL = nil
            icon.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        }
    }

    override var isSelected: Bool {
        didSet { updateFill(fading: false) }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.frame = bounds
        CATransaction.commit()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateFill(fading: false)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateFill(fading: true)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFill(fading: false)
    }

    private func updateFill(fading: Bool) {
        let color = isSelected ? Tokens.selection10 : isHovered ? Tokens.selection5 : .clear
        CATransaction.begin()
        CATransaction.setAnimationDuration(fading ? 0.07 : 0)
        CATransaction.setDisableActions(!fading)
        effectiveAppearance.performAsCurrentDrawingAppearance { fill.backgroundColor = color.cgColor }
        CATransaction.commit()
    }
}

/// The 3-point dot under a running app's icon.
private final class RunningDot: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 1.5
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Running")
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 3), heightAnchor.constraint(equalToConstant: 3)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Tokens.runningDot.cgColor
    }
}
