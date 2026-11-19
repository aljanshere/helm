import AppKit
import HelmCore

final class CalculatorRowView: ListRowView {
    static let height: CGFloat = 124

    private let expression = NSTextField(labelWithString: "")
    private let answer = NSTextField(labelWithString: "")
    private let note = NSTextField(labelWithString: "")
    private let arrow = NSImageView()

    override init() {
        super.init()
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
            // shortcut: size 24 is not measured; set the measured size once the Calculator row is measured.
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
}
