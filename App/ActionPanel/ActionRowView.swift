import AppKit
import HelmCore

/// One action in the ⌘K list: its icon, title, and keys.
final class ActionRowView: NSView {
    /// The selection's and the keycaps' corner radius: the target's AI Chat list rounds both more than the launcher's.
    struct Metrics {
        let rowRadius: CGFloat
        let keycapRadius: CGFloat

        static let launcher = Metrics(rowRadius: 8, keycapRadius: 4)
        static let aiChat = Metrics(rowRadius: 10, keycapRadius: 5)
    }

    private static let iconSize: CGFloat = 16
    private static let iconGap: CGFloat = 8

    let action: Action
    var onClick: () -> Void = {}
    private var symbolLayer: CALayer?

    init(_ action: Action, hasIconColumn: Bool, metrics: Metrics) {
        self.action = action
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = metrics.rowRadius
        layer?.cornerCurve = .continuous
        let title = NSTextField(
            labelWithAttributedString: NSAttributedString(
                string: action.title, attributes: action.style == .destructive ? Tokens.errorText : Tokens.bodyText
            )
        )
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let caps = action.shortcut.map(Keycap.caps(for:)) ?? []
        for cap in caps { cap.layer?.cornerRadius = metrics.keycapRadius }
        let keys = NSStackView(views: caps)
        keys.spacing = 2
        for subview in [title, keys] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            addSubview(subview)
        }
        let titleInset = Tokens.rowPadding + (hasIconColumn ? Self.iconSize + Self.iconGap : 0)
        switch action.icon {
        case .some(.symbol(let name)): addSymbol(name)
        case .some(let icon): addIcon(icon)
        case nil: if let name = ActionIcons.symbol(for: action.id) { addSymbol(name) }
        }
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: titleInset),
            title.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -Tokens.rowTextRise),
            keys.leadingAnchor.constraint(greaterThanOrEqualTo: title.trailingAnchor, constant: Tokens.rowIconGap),
            keys.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.rowPadding),
            keys.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.row)
        setAccessibilityLabel(action.title)
        setAccessibilityIdentifier("helm.actionPanel.row")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The action's own icon, such as the app a paste goes to.
    private func addIcon(_ icon: HelmCore.IconRef) {
        let view = NSImageView(image: Self.image(for: icon))
        view.imageScaling = .scaleProportionallyUpOrDown
        // The row's label already names the app.
        view.cell?.setAccessibilityElement(false)
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            view.centerYAnchor.constraint(equalTo: centerYAnchor),
            view.widthAnchor.constraint(equalToConstant: Self.iconSize),
            view.heightAnchor.constraint(equalToConstant: Self.iconSize)
        ])
    }

    /// A symbol in the title's color, drawn as a masked layer: an image view per row made each ⌘K open about 4 ms
    /// slower (PR #32).
    private func addSymbol(_ name: String) {
        guard let image = ActionIcons.bitmap(for: name) else { return }
        let mask = CALayer()
        mask.contents = image
        // As in an image view, a symbol larger than the icon box shrinks to fit, and a smaller one keeps its size.
        let fits = max(image.width, image.height) <= Int(Self.iconSize * ActionIcons.bitmapScale)
        mask.contentsGravity = fits ? .center : .resizeAspect
        mask.contentsScale = ActionIcons.bitmapScale
        let icon = CALayer()
        icon.mask = mask
        layer?.addSublayer(icon)
        symbolLayer = icon
    }

    override func layout() {
        super.layout()
        let box = CGRect(
            x: Tokens.rowPadding, y: (bounds.height - Self.iconSize) / 2 + Tokens.rowTextRise,
            width: Self.iconSize, height: Self.iconSize
        )
        symbolLayer?.frame = box
        symbolLayer?.mask?.frame = CGRect(origin: .zero, size: box.size)
    }

    private static func image(for icon: HelmCore.IconRef) -> NSImage {
        switch icon {
        case .file(let url): NSWorkspace.shared.icon(forFile: url.path)
        case .symbol(let name): NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
        case .tile(let symbol, let group): TileIcon.image(symbol: symbol, group: group)
        case .window(let command): WindowIcon.image(command)
        case .swatch(let color): ContentIcon.swatch(color)
        case .thumbnail(let url): NSImage(contentsOf: url) ?? NSImage()
        }
    }

    var isSelected = false {
        didSet {
            setAccessibilitySelected(isSelected)
            needsDisplay = true
        }
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = isSelected ? Tokens.selection10.cgColor : nil
        symbolLayer?.backgroundColor = (action.style == .destructive ? Tokens.red : Tokens.textPrimary).cgColor
    }

    /// A double click runs one action: its second press can still reach the row after the first one ran it.
    override func mouseDown(with event: NSEvent) {
        guard event.clickCount < 2 else { return }
        onClick()
    }
}
