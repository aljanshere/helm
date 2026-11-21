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
    }

    override var isSelected: Bool {
        didSet {
            (view as? GridCellView)?.isSelected = isSelected
            view.setAccessibilitySelected(isSelected)
        }
    }
}

/// The selected tile's radial tint: its center in unit layer space (y up), its radius in units, and colors by
/// distance from the center, measured on the target's selected tile [V helm-vm2].
private struct SelectedGlow {
    static let dark = SelectedGlow(
        center: CGPoint(x: 0.5, y: 0.7), radius: 0.7,
        stops: [(0, 0x5D2824), (0.64, 0x5A2A27), (0.79, 0x542624), (1, 0x432424)]
    )
    static let light = SelectedGlow(
        center: CGPoint(x: 0.5, y: 0.5), radius: 0.55,
        stops: [(0, 0xFFC4C0), (0.45, 0xFFC6C2), (0.64, 0xFFCAC6), (0.82, 0xFFCFCC), (1, 0xFFD3D0)]
    )

    let center: CGPoint
    let radius: CGFloat
    let stops: [(location: Double, hex: Int)]

    func apply(to layer: CAGradientLayer) {
        layer.type = .radial
        layer.startPoint = center
        layer.endPoint = CGPoint(x: center.x + radius, y: center.y + radius)
        layer.locations = stops.map { NSNumber(value: $0.location) }
        layer.colors = stops.map { stop in
            CGColor(srgbRed: CGFloat(stop.hex >> 16 & 0xFF) / 255, green: CGFloat(stop.hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(stop.hex & 0xFF) / 255, alpha: 1)
        }
    }
}

/// A tile under every cell. The selected one is a red radial tint inside a 2-point red border, with a 1-point ring of
/// the panel's own tone between them, as the target's reads over the launcher's surface [V helm-vm2].
private final class GridCellView: NSView {
    private static let selectedBorder = Tokens.appearanceColor(dark: 0xFEAFA9, light: 0x7C2D28)
    private static let selectedRing = Tokens.appearanceColor(dark: 0x1A1111, light: 0xF5EDEC)
    private static let borderWidth: CGFloat = 2
    private static let ringWidth: CGFloat = 1

    var isSelected = false {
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
        layer?.backgroundColor = (isSelected ? Self.selectedBorder : Tokens.selection5).cgColor
        ring.isHidden = !isSelected
        ring.backgroundColor = Self.selectedRing.cgColor
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        (isDark ? SelectedGlow.dark : SelectedGlow.light).apply(to: fill)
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
