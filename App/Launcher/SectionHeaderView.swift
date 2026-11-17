import AppKit

/// A section title in Inter 11, 12 points high, with 12 points above it and 8 below.
final class SectionHeaderView: NSTableRowView {
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("helm.sectionHeader")

    private let title = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        identifier = Self.reuseIdentifier
        title.translatesAutoresizingMaskIntoConstraints = false
        addSubview(title)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Tokens.rowPadding),
            title.centerYAnchor.constraint(equalTo: topAnchor, constant: 18)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ text: String, index: Int) {
        setAccessibilityIdentifier("helm.section.\(index)")
        title.attributedStringValue = NSAttributedString(string: text, attributes: Tokens.sectionText)
    }
}
