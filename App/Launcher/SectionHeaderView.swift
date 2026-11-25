import AppKit
import HelmCore

final class SectionHeaderView: NSTableRowView {
    /// The room between the title and the first row of its section.
    private static let gapBelow: CGFloat = 7
    /// The first header has no gap above, and its title reaches 3 pt up into the list's top padding.
    static let firstHeight: CGFloat = 16
    private let title = NSTextField(labelWithString: "")
    /// An 11-point outline gear 12 after the title's last glyph, in the title's color [V helm-vm2].
    private let settings = HoverButton()
    /// Room for the hover fill around the 13-point gear image.
    private static let settingsSize: CGFloat = 20

    init() {
        super.init(frame: .zero)
        clipsToBounds = false
        settings.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Fallback Commands Settings")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold))
        settings.contentTintColor = Tokens.textSecondary
        settings.tracksPointer = false
        settings.toolTip = "Fallback Commands Settings"
        settings.target = self
        settings.action = #selector(settingsPressed)
        settings.setAccessibilityIdentifier("helm.section.settings")
        // AppKit lists the button's cell, not the button, in the Accessibility tree.
        settings.cell?.setAccessibilityIdentifier("helm.section.settings")
        // A long query truncates the title, never the gear.
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        settings.setContentCompressionResistancePriority(.required, for: .horizontal)
        for view in [title, settings] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            // Centered where the 13-wide image sat 10 after the title, so the glyph keeps its place.
            settings.centerXAnchor.constraint(equalTo: title.trailingAnchor, constant: 10 + 13 / 2),
            settings.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            settings.widthAnchor.constraint(equalToConstant: Self.settingsSize),
            settings.heightAnchor.constraint(equalToConstant: Self.settingsSize),
            settings.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -Tokens.rowPadding),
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

    /// The gear under a point in the table's coordinates, also above the header, where its circle reaches past the
    /// header's frame.
    func gear(at point: NSPoint) -> NSView? {
        settings.hitTest(convert(point, from: superview))
    }

    func hoverGear(_ hit: NSView?) {
        settings.isHovered = hit === settings
    }

    func configure(_ text: String, showsSettings: Bool) {
        title.attributedStringValue = NSAttributedString(string: text, attributes: Tokens.sectionText)
        settings.isHidden = !showsSettings
    }

    /// The Commands page orders the fallbacks. The app delegate takes the action, as the About menu's Settings does.
    @objc private func settingsPressed() {
        NSApp.sendAction(#selector(AppDelegate.openSettings(_:)), to: nil, from: SettingsPage.commands)
    }
}
