import AppKit

/// A grid section's title.
final class GridHeader: NSView, NSCollectionViewElement {
    static let identifier = NSUserInterfaceItemIdentifier("helm.grid.header")

    private let title = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        title.translatesAutoresizingMaskIntoConstraints = false
        addSubview(title)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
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
