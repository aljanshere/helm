import AppKit

final class SectionHeaderView: NSTableRowView {
    private let title = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        title.translatesAutoresizingMaskIntoConstraints = false
        addSubview(title)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Tokens.rowPadding),
            // Pinned to the bottom, so the first header, which drops the gap above, keeps its title in place.
            title.centerYAnchor.constraint(
                equalTo: bottomAnchor, constant: -(Tokens.sectionGapBelow + Tokens.sectionTitleHeight / 2)
            )
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ text: String) {
        title.attributedStringValue = NSAttributedString(string: text, attributes: Tokens.sectionText)
    }
}
