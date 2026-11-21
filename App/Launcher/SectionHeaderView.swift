import AppKit

final class SectionHeaderView: NSTableRowView {
    /// The room between the title and the first row of its section.
    private static let gapBelow: CGFloat = 7
    /// The first header has no gap above, and its title reaches 3 pt up into the list's top padding.
    static let firstHeight: CGFloat = 16
    private let title = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        clipsToBounds = false
        title.translatesAutoresizingMaskIntoConstraints = false
        addSubview(title)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Tokens.rowPadding),
            // Pinned to the bottom, so the first header, which drops the gap above, keeps its title in place.
            title.centerYAnchor.constraint(
                equalTo: bottomAnchor, constant: -(Self.gapBelow + Tokens.sectionTitleHeight / 2)
            )
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ text: String) {
        title.attributedStringValue = NSAttributedString(string: text, attributes: Tokens.sectionText)
    }
}
