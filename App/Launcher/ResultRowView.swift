import AppKit
import HelmCore

final class ResultRowView: NSTableRowView {
    private let icon = SymbolImageView()
    private let runningDot = RunningDot()
    private let title = NSTextField(labelWithString: "")
    private let subtitle = NSTextField(labelWithString: "")
    private let typeLabel = NSTextField(labelWithString: "")
    private let fill = CALayer()
    private var iconURL: URL?
    private var isHovered = false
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

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        fill.cornerRadius = Tokens.rowRadius
        fill.cornerCurve = .continuous
        layer?.addSublayer(fill)
        icon.imageScaling = .scaleProportionallyUpOrDown
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        subtitle.setContentCompressionResistancePriority(.defaultLow - 1, for: .horizontal)
        for view in [icon, runningDot, title, subtitle, typeLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            subtitleLeading,
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: Tokens.rowIconSize),
            icon.heightAnchor.constraint(equalToConstant: Tokens.rowIconSize),
            runningDot.centerXAnchor.constraint(equalTo: icon.centerXAnchor),
            runningDot.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 5),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: Tokens.rowIconGap),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            subtitle.centerYAnchor.constraint(equalTo: centerYAnchor),
            typeLabel.leadingAnchor.constraint(greaterThanOrEqualTo: subtitle.trailingAnchor, constant: 16),
            typeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.rowPadding),
            typeLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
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
        caps.setViews(keys.map(Keycap.init), in: .center)
        caps.setAccessibilityValue(keys.joined())
        caps.isHidden = keys.isEmpty
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var showsRunning: Bool {
        get { !runningDot.isHidden }
        set { runningDot.isHidden = !newValue }
    }

    func configure(_ item: RootItem, preferences: ItemPreferences?) {
        isHovered = false
        updateFill(fading: false)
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
        typeLabel.attributedStringValue = NSAttributedString(
            string: item.kind.typeLabel, attributes: Tokens.secondaryText
        )
        switch item.icon {
        case .file(let url):
            iconURL = url
            icon.image = IconCache.shared.icon(for: url) { [weak self] image in
                guard let self, iconURL == url else { return }
                icon.image = image
            }
        case .symbol(let name):
            iconURL = nil
            icon.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        case .tile(let symbol, let color):
            iconURL = nil
            icon.image = TileIcon.image(symbol: symbol, color: color)
        }
    }

    override var isSelected: Bool {
        didSet {
            updateFill(fading: false)
            hotkeyCaps?.isHidden = !isSelected || hotkey == nil
        }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.frame = bounds
        CATransaction.commit()
        guard let badge, !badge.isHidden else { return }
        badge.frame = NSRect(
            x: title.frame.maxX + Tokens.rowPadding, y: ((bounds.height - AliasBadge.height) / 2).rounded(),
            width: badge.width, height: AliasBadge.height
        )
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateFill(fading: false)
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateFill(fading: true)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFill(fading: false)
    }

    private func updateFill(fading: Bool) {
        let color = isSelected ? Tokens.selection10 : isHovered ? Tokens.selection5 : .clear
        CATransaction.begin()
        CATransaction.setAnimationDuration(fading ? 0.07 : 0)
        CATransaction.setDisableActions(!fading)
        effectiveAppearance.performAsCurrentDrawingAppearance { fill.backgroundColor = color.cgColor }
        CATransaction.commit()
    }
}

private final class RunningDot: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 1.5
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Running")
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 3), heightAnchor.constraint(equalToConstant: 3)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Tokens.runningDot.cgColor
    }
}
