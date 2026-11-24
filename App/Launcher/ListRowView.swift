import AppKit

/// A result row's rounded fill: `selection10` when selected, `selection5` while `ResultsTableView` hovers it.
class ListRowView: NSTableRowView, NumberHinting {
    private let fill = CALayer()
    let numberHint = NumberHint()

    /// Set only by `ResultsTableView`, which keeps one hovered row for the whole list.
    var isHovered = false {
        didSet {
            guard isHovered != oldValue else { return }
            updateFill(fading: !isHovered)
        }
    }

    /// Space above the fill, for a row that stands apart from the rows above it.
    var fillTopInset: CGFloat = 0

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        fill.cornerRadius = Tokens.rowRadius
        fill.cornerCurve = .continuous
        layer?.addSublayer(fill)
        addNumberHint()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isSelected: Bool {
        didSet { updateFill(fading: false) }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.frame = bounds.divided(atDistance: fillTopInset, from: isFlipped ? .minYEdge : .maxYEdge).remainder
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFill(fading: false)
    }

    private func updateFill(fading: Bool) {
        let color = isSelected ? Tokens.selection10 : isHovered ? Tokens.selection5 : .clear
        CATransaction.begin()
        let fades = fading && !Motion.isReduced
        CATransaction.setAnimationDuration(fades ? Motion.hoverOut : 0)
        CATransaction.setDisableActions(!fades)
        effectiveAppearance.performAsCurrentDrawingAppearance { fill.backgroundColor = color.cgColor }
        CATransaction.commit()
    }
}
