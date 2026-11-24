import AppKit

/// A section's title over its rows in the action panel.
final class SectionTitle: NSView {
    init(_ text: String) {
        super.init(frame: .zero)
        let label = NSTextField(
            labelWithAttributedString: NSAttributedString(string: text, attributes: Tokens.sectionText)
        )
        label.setAccessibilityIdentifier("helm.actionPanel.section")
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

/// The line between two untitled sections of the launcher's action panel.
final class Separator: NSView {
    init() {
        super.init(frame: .zero)
        let line = NSBox()
        line.boxType = .custom
        line.borderWidth = 0
        line.fillColor = Tokens.separator
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.centerYAnchor.constraint(equalTo: centerYAnchor),
            line.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
