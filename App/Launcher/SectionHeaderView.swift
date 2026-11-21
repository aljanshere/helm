import AppKit

final class SectionHeaderView: NSTableRowView {
    /// The room between the title and the first row of its section.
    private static let gapBelow: CGFloat = 7
    /// The first header has no gap above, and its title reaches 3 pt up into the list's top padding.
    static let firstHeight: CGFloat = 16
    private let title = NSTextField(labelWithString: "")
    /// A gear after the fallback section's title that opens the Commands settings.
    private let settings = NSButton()
    private var onSettings: (() -> Void)?

    init() {
        super.init(frame: .zero)
        clipsToBounds = false
        settings.isBordered = false
        settings.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Fallback Commands Settings")
        settings.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .regular)
        settings.contentTintColor = Tokens.textSecondary
        settings.target = self
        settings.action = #selector(openSettings)
        settings.setAccessibilityIdentifier("helm.results.fallbackSettings")
        for view in [title, settings] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Tokens.rowPadding - 22),
            // Pinned to the bottom, so the first header, which drops the gap above, keeps its title in place.
            title.centerYAnchor.constraint(
                equalTo: bottomAnchor, constant: -(Self.gapBelow + Tokens.sectionTitleHeight / 2)
            ),
            settings.leadingAnchor.constraint(equalTo: title.trailingAnchor, constant: 10),
            settings.centerYAnchor.constraint(equalTo: title.centerYAnchor, constant: -0.5)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ text: String, onSettings: (() -> Void)? = nil) {
        title.attributedStringValue = NSAttributedString(string: text, attributes: Tokens.sectionText)
        self.onSettings = onSettings
        settings.isHidden = onSettings == nil
    }

    @objc private func openSettings() {
        onSettings?()
    }
}
