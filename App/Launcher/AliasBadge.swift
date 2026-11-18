import AppKit
import HelmCore

final class AliasBadge: NSView {
    static let height: CGFloat = 18
    private static let padding: CGFloat = 6

    private let label = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: centerXAnchor),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityIdentifier("helm.aliasBadge")
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The row places the badge by frame, so the badge reports the width its text needs.
    var width: CGFloat {
        max(Self.height, (label.intrinsicContentSize.width + 2 * Self.padding).rounded(.up))
    }

    var alias: Alias? {
        didSet {
            isHidden = alias == nil
            label.attributedStringValue = NSAttributedString(
                string: alias?.display ?? "", attributes: Tokens.secondaryText
            )
            setAccessibilityValue(alias?.text)
        }
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Tokens.surface.cgColor
    }
}
