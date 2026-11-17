import AppKit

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
            title.centerYAnchor.constraint(
                equalTo: topAnchor, constant: Tokens.sectionGapAbove + Tokens.sectionTitleHeight / 2
            )
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ text: String) {
        title.attributedStringValue = NSAttributedString(string: text, attributes: Tokens.sectionText)
    }
}
