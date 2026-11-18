import AppKit
import HelmCore

final class CalculatorRowView: NSTableRowView {
    static let height: CGFloat = 124

    private let expression = NSTextField(labelWithString: "")
    private let answer = NSTextField(labelWithString: "")
    private let note = NSTextField(labelWithString: "")
    private let arrow = NSImageView()
    private let fill = CALayer()
    private var isHovered = false

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        fill.cornerRadius = Tokens.rowRadius
        fill.cornerCurve = .continuous
        layer?.addSublayer(fill)
        arrow.image = NSImage(systemSymbolName: "arrow.right", accessibilityDescription: nil)
        arrow.contentTintColor = Tokens.textTertiary
        expression.setAccessibilityIdentifier("helm.calculator.expression")
        answer.setAccessibilityIdentifier("helm.calculator.answer")
        note.setAccessibilityIdentifier("helm.calculator.note")
        note.font = Tokens.inter(size: 13, weight: 400)
        note.textColor = Tokens.textSecondary
        note.alignment = .center
        note.lineBreakMode = .byTruncatingTail
        note.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for view in [expression, arrow, answer, note] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        for label in [expression, answer] {
            // shortcut: size 24 is not measured against the target app's Calculator row; match it when measured.
            label.font = Tokens.inter(size: 24, weight: 400)
            label.textColor = Tokens.textPrimary
            label.lineBreakMode = .byTruncatingTail
            label.alignment = .center
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        arrow.setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            expression.widthAnchor.constraint(equalTo: answer.widthAnchor),
            arrow.centerXAnchor.constraint(equalTo: centerXAnchor),
            arrow.centerYAnchor.constraint(equalTo: centerYAnchor),
            expression.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.headerPadding),
            expression.trailingAnchor.constraint(equalTo: arrow.leadingAnchor, constant: -Tokens.headerPadding),
            expression.centerYAnchor.constraint(equalTo: centerYAnchor),
            answer.leadingAnchor.constraint(equalTo: arrow.trailingAnchor, constant: Tokens.headerPadding),
            answer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.headerPadding),
            answer.centerYAnchor.constraint(equalTo: centerYAnchor),
            note.leadingAnchor.constraint(equalTo: answer.leadingAnchor),
            note.trailingAnchor.constraint(equalTo: answer.trailingAnchor),
            note.topAnchor.constraint(equalTo: answer.bottomAnchor, constant: 4)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(expression text: String, result: CalcResult) {
        isHovered = false
        updateFill(fading: false)
        expression.stringValue = text
        answer.stringValue = result.answer
        guard case .currency = result else {
            note.stringValue = ""
            note.isHidden = true
            return
        }
        // ExchangeRate-API's terms for the open endpoint require this attribution wherever its rates show.
        note.stringValue = [result.note, "Rates by ExchangeRate-API"].compactMap(\.self).joined(separator: " · ")
        note.isHidden = false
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
