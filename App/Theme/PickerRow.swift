import AppKit
import HelmCore

/// One option of `PickerWindow`: its icon and title, with a rounded fill while highlighted.
@MainActor
final class PickerRow: NSView {
    private let onClick: () -> Void

    var isHighlighted = false {
        didSet {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                layer?.backgroundColor = (isHighlighted ? Tokens.selection10 : .clear).cgColor
            }
            setAccessibilitySelected(isHighlighted)
        }
    }

    init(_ option: PickerOption<String>, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        let title = NSTextField(labelWithAttributedString: NSAttributedString(
            string: option.title, attributes: Tokens.bodyText
        ))
        let icon = SymbolImageView()
        icon.image = option.icon.flatMap(PickerWindow.image)
        icon.contentTintColor = Tokens.textPrimary
        icon.imageScaling = .scaleProportionallyDown
        // Symbols draw at their own size; a 16-point box would shrink wide ones such as the photo. App icons fit 16.
        let iconBox: CGFloat = if case .symbol = option.icon { 20 } else { 16 }
        for view in [icon, title] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(lessThanOrEqualToConstant: iconBox),
            icon.heightAnchor.constraint(lessThanOrEqualToConstant: iconBox),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
            title.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -Tokens.rowTextRise)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.menuItem)
        setAccessibilityLabel(option.title)
        setAccessibilityIdentifier("helm.picker.row")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The title label would take the click otherwise.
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
