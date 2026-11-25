import AppKit

/// Measured on the target grid: 83-point tiles 8 apart and 16 from the panel's sides, a 24-point section title band
/// above each tile row, and 8 more between sections [V helm-vm2]. Each cell's inset makes half of a gap.
@MainActor
enum GridLayout {
    private static let cellInset: CGFloat = 4
    private static let headerHeight: CGFloat = 20
    private static let sectionGap: CGFloat = 4

    static func make(columns: Int) -> NSCollectionViewLayout {
        let fraction = 1 / CGFloat(columns)
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(fraction), heightDimension: .fractionalHeight(1)
        ))
        item.contentInsets = NSDirectionalEdgeInsets(
            top: cellInset, leading: cellInset, bottom: cellInset, trailing: cellInset
        )
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1), heightDimension: .fractionalWidth(fraction)
        ), subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.contentInsets = NSDirectionalEdgeInsets(
            top: 0, leading: cellInset, bottom: sectionGap, trailing: cellInset
        )
        section.boundarySupplementaryItems = [NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1), heightDimension: .absolute(headerHeight)
            ),
            elementKind: NSCollectionView.elementKindSectionHeader, alignment: .top
        )]
        return NSCollectionViewCompositionalLayout(section: section)
    }
}

final class GridCellItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("helm.grid.cell")

    private let label = NSTextField(labelWithString: "")
    let numberHint = NumberHint()

    override func loadView() {
        let cellView = GridCellView()
        // A 38-point glyph, as the target's [V helm-vm2].
        label.font = .systemFont(ofSize: 41)
        label.textColor = Tokens.textPrimary
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        cellView.addSubview(label)
        cellView.addSubview(numberHint)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: cellView.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: cellView.centerYAnchor),
            numberHint.topAnchor.constraint(equalTo: cellView.topAnchor, constant: 4),
            numberHint.trailingAnchor.constraint(equalTo: cellView.trailingAnchor, constant: -4)
        ])
        view = cellView
    }

    func configure(_ cell: GridCell) {
        label.stringValue = cell.value
        view.setAccessibilityLabel(cell.name)
        (view as? GridCellView)?.tint = EmojiTint.color(of: cell.value)
    }

    override var isSelected: Bool {
        didSet {
            (view as? GridCellView)?.isSelected = isSelected
            view.setAccessibilitySelected(isSelected)
        }
    }

    /// Set only by the grid, which keeps one hovered cell, as `ResultsTableView` keeps one hovered row.
    var isHovered = false {
        didSet { (view as? GridCellView)?.isHovered = isHovered }
    }
}

/// The selected tile's look, each part its emoji's tint mixed into a fixed color, fitted on the target's selected
/// tiles of four emoji [V, Aljan's shots]: a 2-point border, a 1-point ring, and a radial glow of the tint over the
/// tile, its center in unit layer space (y up), its radius in units, and the tint's share by distance from the center.
private struct SelectedTile {
    static let dark = SelectedTile(
        border: (0xFFFFFF, 0.43), ring: (0x000000, 0.06), base: 0x212224,
        center: CGPoint(x: 0.5, y: 0.7), radius: 0.7, glow: [(0, 0.28), (0.5, 0.23), (0.8, 0.21), (1, 0.14)]
    )
    /// Fitted on the target's one light selected tile, a red emoji's [V helm-vm2].
    static let light = SelectedTile(
        border: (0x000000, 0.51), ring: (0xFFFFFF, 0.1), base: 0xFFFFFF,
        center: CGPoint(x: 0.5, y: 0.5), radius: 0.55,
        glow: [(0, 0.315), (0.45, 0.3), (0.64, 0.28), (0.82, 0.26), (1, 0.235)]
    )

    /// A fixed color and the tint's share in it.
    let border: (hex: Int, tint: CGFloat)
    let ring: (hex: Int, tint: CGFloat)
    let base: Int
    let center: CGPoint
    let radius: CGFloat
    let glow: [(location: Double, tint: CGFloat)]

    static func mix(_ hex: Int, _ tint: CGColor, _ share: CGFloat) -> CGColor {
        let fixed = [hex >> 16 & 0xFF, hex >> 8 & 0xFF, hex & 0xFF].map { CGFloat($0) / 255 }
        let mixed = zip(fixed, tint.components ?? []).map { $0 + ($1 - $0) * share }
        return CGColor(srgbRed: mixed[0], green: mixed[1], blue: mixed[2], alpha: 1)
    }

    func apply(_ tint: CGColor, border borderLayer: CALayer, ring ringLayer: CALayer, fill: CAGradientLayer) {
        borderLayer.backgroundColor = Self.mix(border.hex, tint, border.tint)
        ringLayer.backgroundColor = Self.mix(ring.hex, tint, ring.tint)
        fill.backgroundColor = Self.mix(base, tint, 0)
        fill.type = .radial
        fill.startPoint = center
        fill.endPoint = CGPoint(x: center.x + radius, y: center.y + radius)
        fill.locations = glow.map { NSNumber(value: $0.location) }
        fill.colors = glow.map { tint.copy(alpha: $0.tint) as Any }
    }
}

/// A tile under every cell. The selected one wears its emoji's tint: a glow inside a light border, with a dark ring
/// between them, as the target's reads over the launcher's surface.
private final class GridCellView: NSView {
    private static let borderWidth: CGFloat = 2
    private static let ringWidth: CGFloat = 1

    var isSelected = false {
        didSet { needsDisplay = true }
    }
    var isHovered = false {
        didSet { if isHovered != oldValue { needsDisplay = true } }
    }
    var tint = CGColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1) {
        didSet { needsDisplay = true }
    }
    private let ring = CALayer()
    private let fill = CAGradientLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = Tokens.rowRadius
        layer?.cornerCurve = .continuous
        ring.cornerCurve = .continuous
        fill.cornerCurve = .continuous
        layer?.addSublayer(ring)
        ring.addSublayer(fill)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        // The ring and fill are plain sublayers, so a change would fade in over 0.25 s and show the border's color
        // through the new tile's fill.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        ring.isHidden = !isSelected
        guard isSelected, let layer else {
            layer?.backgroundColor = (isHovered ? Tokens.selection10 : Tokens.selection5).cgColor
            return
        }
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        (isDark ? SelectedTile.dark : SelectedTile.light).apply(tint, border: layer, ring: ring, fill: fill)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ring.frame = bounds.insetBy(dx: Self.borderWidth, dy: Self.borderWidth)
        ring.cornerRadius = Tokens.rowRadius - Self.borderWidth
        fill.frame = ring.bounds.insetBy(dx: Self.ringWidth, dy: Self.ringWidth)
        fill.cornerRadius = ring.cornerRadius - Self.ringWidth
        CATransaction.commit()
    }
}
