import AppKit

/// A grid section's title, then its cell count in a dimmer tone.
final class GridHeader: NSView, NSCollectionViewElement {
    static let identifier = NSUserInterfaceItemIdentifier("helm.grid.header")
    private static let countAttributes = Tokens.sectionText.merging([.foregroundColor: Tokens.textTertiary]) { $1 }

    private let title = NSTextField(labelWithString: "")
    private let count = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        // The title's ink starts 16 from the panel's side, over the tiles' edge, and its middle sits 11 under the
        // band's top; the count's ink starts 14 after the title's [V helm-vm2].
        let stack = NSStackView(views: [title, count])
        stack.spacing = 11
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            stack.centerYAnchor.constraint(equalTo: topAnchor, constant: 11)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ text: String, count cells: Int) {
        title.attributedStringValue = NSAttributedString(string: text, attributes: Tokens.sectionText)
        count.attributedStringValue = NSAttributedString(string: "\(cells)", attributes: Self.countAttributes)
    }
}
