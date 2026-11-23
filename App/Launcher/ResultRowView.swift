import AppKit
import HelmCore

final class ResultRowView: ListRowView {
    private let icon = SymbolImageView()
    private let title = NSTextField(labelWithString: "")
    private let subtitle = NSTextField(labelWithString: "")
    private let typeLabel = NSTextField(labelWithString: "")
    private var iconURL: URL?
    private var kindLabel = ""
    // The badge and keycaps are added on first use, so the rows of items with neither lay out as before H05.
    private var badge: AliasBadge?
    private var hotkeyCaps: NSStackView?
    private var hotkey: KeyCombo?
    private var menuCaps: NSStackView?
    private var menuKeys: [String] = []
    // The badge sits by frame in the room this constant leaves, so a row that gains or loses an alias on reuse
    // changes one constant instead of swapping constraints.
    private lazy var subtitleLeading = subtitle.leadingAnchor.constraint(
        equalTo: title.trailingAnchor, constant: Tokens.rowIconGap
    )
    /// `fileIconSize` for app and file icons, `rowIconSize` for tiles and symbols, centered on the same slot.
    private lazy var iconSize = icon.widthAnchor.constraint(equalToConstant: Tokens.rowIconSize)

    override init() {
        super.init()
        icon.imageScaling = .scaleProportionallyUpOrDown
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        subtitle.setContentCompressionResistancePriority(.defaultLow - 1, for: .horizontal)
        for view in [icon, title, subtitle, typeLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            subtitleLeading,
            iconSize,
            icon.centerXAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding + Tokens.rowIconSize / 2),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.heightAnchor.constraint(equalTo: icon.widthAnchor),
            title.leadingAnchor.constraint(
                equalTo: leadingAnchor, constant: Tokens.rowPadding + Tokens.rowIconSize + Tokens.rowIconGap
            ),
            title.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -Tokens.rowTextRise),
            subtitle.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -Tokens.rowTextRise),
            typeLabel.leadingAnchor.constraint(greaterThanOrEqualTo: subtitle.trailingAnchor, constant: 16),
            typeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.rowPadding),
            typeLabel.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -Tokens.rowTextRise)
        ])
        typeLabel.wantsLayer = true
        typeLabel.layer?.mask = labelFade
        labelFade.startPoint = CGPoint(x: 0, y: 0.5)
        labelFade.endPoint = CGPoint(x: 1, y: 0.5)
        fadeTypeLabel(under: false)
        numberHint.onShownChange = { [unowned self] shows in
            hintRoom.isActive = shows
            fadeTypeLabel(under: shows)
        }
    }

    /// The number hint covers the type label's end, which fades out before it, and pushes the keycaps left when the
    /// label is too short to hold it.
    private lazy var hintRoom = typeLabel.widthAnchor.constraint(
        greaterThanOrEqualToConstant: Self.hintWidth + Self.hintGap
    )
    private let labelFade = CAGradientLayer()
    private static let hintWidth: CGFloat = 18
    private static let hintGap: CGFloat = 4
    private static let fadeLength: CGFloat = 8

    private func fadeTypeLabel(under shows: Bool) {
        let opaque = NSColor.black.cgColor
        let clear = NSColor.clear.cgColor
        CATransaction.begin()
        CATransaction.setAnimationDuration(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.12)
        labelFade.colors = shows ? [opaque, opaque, clear, clear] : [opaque, opaque, opaque, opaque]
        CATransaction.commit()
    }

    private func makeBadge() -> AliasBadge {
        let badge = AliasBadge()
        addSubview(badge)
        self.badge = badge
        return badge
    }

    /// All four modifiers together are the Hyper key's combination, so they show as one "Hyper" keycap.
    private static func caps(for hotkey: KeyCombo) -> [Keycap] {
        let hyper: Modifiers = [.ctrl, .opt, .shift, .cmd]
        guard hotkey.modifiers == hyper else { return Keycap.caps(for: hotkey) }
        return [Keycap("Hyper")] + Keycap.caps(for: KeyCombo(keyCode: hotkey.keyCode, modifiers: []))
    }

    private func makeHotkeyCaps() -> NSStackView {
        let caps = makeCaps(identifier: "helm.rowHotkey")
        hotkeyCaps = caps
        return caps
    }

    private func makeCaps(identifier: String) -> NSStackView {
        let caps = NSStackView()
        caps.spacing = 2
        caps.setAccessibilityElement(true)
        caps.setAccessibilityRole(.group)
        caps.setAccessibilityIdentifier(identifier)
        caps.translatesAutoresizingMaskIntoConstraints = false
        addSubview(caps)
        NSLayoutConstraint.activate([
            caps.trailingAnchor.constraint(equalTo: typeLabel.leadingAnchor, constant: -Tokens.rowPadding),
            caps.leadingAnchor.constraint(greaterThanOrEqualTo: title.trailingAnchor, constant: 16),
            caps.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        return caps
    }

    /// A menu item's shortcut shows on every row, not only the selected one, as it does in the app's menu.
    private func showMenuKeys(of item: RootItem) {
        let keys = if case .menuItem(let record) = item.kind { record.shortcut?.keycaps ?? [] } else { [String]() }
        guard keys != menuKeys else { return }
        menuKeys = keys
        let caps = menuCaps ?? makeCaps(identifier: "helm.rowMenuShortcut")
        menuCaps = caps
        caps.setViews(keys.map { Keycap($0) }, in: .center)
        caps.setAccessibilityValue(keys.joined())
        caps.isHidden = keys.isEmpty
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A running app says "Running" where its type label stands.
    var showsRunning = false {
        didSet { showTypeLabel() }
    }

    private func showTypeLabel() {
        typeLabel.attributedStringValue = NSAttributedString(
            string: showsRunning ? "Running" : kindLabel, attributes: Tokens.secondaryText
        )
    }

    func configure(_ item: RootItem, preferences: ItemPreferences?) {
        title.attributedStringValue = NSAttributedString(string: item.title, attributes: Tokens.bodyText)
        let alias = preferences?.alias
        if badge?.alias != alias, badge != nil || alias != nil {
            let badge = badge ?? makeBadge()
            badge.alias = alias
            let room = alias == nil ? 0 : Tokens.rowPadding + badge.width
            subtitleLeading.constant = Tokens.rowIconGap + room
        }
        if hotkey != preferences?.hotkey {
            hotkey = preferences?.hotkey
            let caps = hotkeyCaps ?? makeHotkeyCaps()
            caps.setViews(hotkey.map(Self.caps(for:)) ?? [], in: .center)
            caps.setAccessibilityValue(hotkey?.description)
        }
        showMenuKeys(of: item)
        hotkeyCaps?.isHidden = !isSelected || hotkey == nil
        subtitle.attributedStringValue = NSAttributedString(
            string: item.subtitle ?? "", attributes: Tokens.secondaryText
        )
        subtitle.isHidden = item.subtitle == nil
        kindLabel = item.kind.typeLabel
        showTypeLabel()
        showIcon(item.icon)
        if case .file = item.kind { iconSize.constant = Tokens.documentIconSize }
    }

    private func showIcon(_ itemIcon: HelmCore.IconRef) {
        iconSize.constant = if case .file = itemIcon { Tokens.fileIconSize } else { Tokens.rowIconSize }
        switch itemIcon {
        case .file(let url):
            iconURL = url
            icon.image = IconCache.shared.icon(for: url) { [weak self] image in
                guard let self, iconURL == url else { return }
                icon.image = image
            }
        case .symbol(let name):
            iconURL = nil
            icon.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        case .tile(let symbol, let group):
            iconURL = nil
            icon.image = TileIcon.image(symbol: symbol, group: group)
        case .swatch(let color):
            iconURL = nil
            icon.image = ContentIcon.swatch(color)
        case .thumbnail(let url):
            iconURL = url
            icon.image = ContentIcon.thumbnail(url) { [weak self] image in
                guard let self, iconURL == url else { return }
                icon.image = image
            }
        case .window(let command):
            iconURL = nil
            icon.image = WindowIcon.image(command)
        }
    }

    override var isSelected: Bool {
        didSet { hotkeyCaps?.isHidden = !isSelected || hotkey == nil }
    }

    override func layout() {
        super.layout()
        let width = max(typeLabel.bounds.width, 1)
        let fadeEnd = max(width - Self.hintWidth - Self.hintGap, 0)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        labelFade.frame = typeLabel.bounds
        labelFade.locations = [0, max(fadeEnd - Self.fadeLength, 0), fadeEnd, width].map { NSNumber(value: $0 / width) }
        CATransaction.commit()
        guard let badge, !badge.isHidden else { return }
        badge.frame = NSRect(
            x: title.frame.maxX + Tokens.rowPadding, y: ((bounds.height - AliasBadge.height) / 2).rounded(),
            width: badge.width, height: AliasBadge.height
        )
    }
}
