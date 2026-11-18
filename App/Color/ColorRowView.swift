import AppKit
import HelmCore

/// The inline Color row: a swatch, then the hex, RGB, and HSL forms of the typed color.
final class ColorRowView: NSTableRowView {
    static let height: CGFloat = 124
    private static let swatchSize: CGFloat = 84

    private let swatch = NSView()
    private let hex = NSTextField(labelWithString: "")
    private let rgb = NSTextField(labelWithString: "")
    private let hsl = NSTextField(labelWithString: "")
    private let fill = CALayer()
    private var color: ColorValue?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        fill.cornerRadius = Tokens.rowRadius
        fill.cornerCurve = .continuous
        layer?.addSublayer(fill)
        swatch.wantsLayer = true
        swatch.layer?.cornerRadius = Tokens.rowRadius
        swatch.layer?.cornerCurve = .continuous
        swatch.layer?.borderWidth = 1
        swatch.setAccessibilityElement(true)
        swatch.setAccessibilityRole(.image)
        swatch.setAccessibilityLabel("Color Swatch")
        let forms = NSStackView(views: [hex, rgb, hsl])
        forms.orientation = .vertical
        forms.alignment = .leading
        forms.spacing = 6
        for view in [swatch, forms] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            swatch.leadingAnchor.constraint(equalTo: leadingAnchor, constant: (Self.height - Self.swatchSize) / 2),
            swatch.centerYAnchor.constraint(equalTo: centerYAnchor),
            swatch.widthAnchor.constraint(equalToConstant: Self.swatchSize),
            swatch.heightAnchor.constraint(equalToConstant: Self.swatchSize),
            forms.leadingAnchor.constraint(equalTo: swatch.trailingAnchor, constant: Tokens.headerPadding),
            forms.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Tokens.rowPadding),
            forms.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ color: ColorValue) {
        self.color = color
        hex.attributedStringValue = NSAttributedString(string: color.hex, attributes: Tokens.colorHexText)
        rgb.attributedStringValue = NSAttributedString(string: color.rgb, attributes: Tokens.secondaryText)
        hsl.attributedStringValue = NSAttributedString(string: color.hsl, attributes: Tokens.secondaryText)
        updateLayers()
    }

    override var isSelected: Bool {
        didSet { updateLayers() }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.frame = bounds
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateLayers()
    }

    private func updateLayers() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            fill.backgroundColor = (isSelected ? Tokens.selection10 : .clear).cgColor
            swatch.layer?.borderColor = Tokens.separator.cgColor
        }
        swatch.layer?.backgroundColor = color.map { color in
            NSColor(
                srgbRed: CGFloat(color.red) / 255, green: CGFloat(color.green) / 255, blue: CGFloat(color.blue) / 255,
                alpha: CGFloat(color.alpha) / 255
            ).cgColor
        }
        CATransaction.commit()
    }
}
