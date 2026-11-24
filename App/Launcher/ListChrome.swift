import AppKit

extension ResultsTableView {
    /// The view spans to the panel's right edge, so the knob sits in the list padding beside the rows, from 3 points
    /// under the search header to 2 above the footer.
    func setUpChrome() {
        verticalScroller = ListScroller()
        hasVerticalScroller = true
        scrollerStyle = .overlay
        automaticallyAdjustsContentInsets = false
        let padding = Tokens.listPadding
        contentInsets = NSEdgeInsets(top: padding, left: 0, bottom: Tokens.footerHeight + padding, right: padding)
        scrollerInsets = NSEdgeInsets(top: -8, left: 0, bottom: -9.5, right: -padding)
        wantsLayer = true
        layer?.mask = ListFade()
    }

    func fitFade() {
        (layer?.mask as? ListFade)?.fit(bounds, scrolled: contentView.bounds.minY + contentInsets.top)
    }

    /// The first section header is shorter than its gear's circle, which reaches above the table into the top
    /// padding. The clip view tests only points over the table, so the list asks that header for its gear first.
    /// The table passes a press to a view inside it only over a row, so the list takes the press itself and hands
    /// it to the gear.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard frame.contains(point), let gear = gear(at: point) else { return super.hitTest(point) }
        return NSApp.currentEvent?.type == .leftMouseDown ? self : gear
    }

    override func mouseDown(with event: NSEvent) {
        guard let superview, let gear = gear(at: superview.convert(event.locationInWindow, from: nil)) else {
            return super.mouseDown(with: event)
        }
        gear.mouseDown(with: event)
    }

    /// The first header's gear under a point in the list's superview.
    private func gear(at point: NSPoint) -> NSView? {
        // `rowView(atRow:)` throws for a row the table does not have, such as row 0 of an empty list.
        guard let table = documentView as? NSTableView, table.numberOfRows > 0,
              let header = table.rowView(atRow: 0, makeIfNecessary: false) as? SectionHeaderView
        else { return nil }
        return header.gear(at: table.convert(point, from: superview))
    }

    /// The list lights the section gear as it lights its rows: AppKit ends a tracking area at the table's top, and
    /// the first header's gear draws above it.
    func hoverGear(_ hit: NSView?) {
        (documentView as? NSTableView)?.enumerateAvailableRowViews { view, _ in
            (view as? SectionHeaderView)?.hoverGear(hit)
        }
    }
}

/// The list's mask: rows fade out as they scroll under the footer pills or up under the search header, so a row
/// there reads as covered. At rest at the top nothing is covered, so the top fade grows in with the first points of
/// scroll and the first section title stays whole.
final class ListFade: CAGradientLayer {
    /// Opacity by distance in points above the list's bottom edge.
    private static let bottomStops: [(height: CGFloat, alpha: CGFloat)] = [
        (0, 0.05), (25, 0.15), (40, 0.28), (50, 0.43), (60, 0.65), (70, 1)
    ]
    /// Opacity by distance in points below the list's top edge, nearest stop last.
    private static let topStops: [(height: CGFloat, alpha: CGFloat)] = [
        (24, 1), (16, 0.9), (8, 0.82), (6, 0.78), (0, 0)
    ]

    override init() {
        super.init()
        // The scroll view's layer is flipped, so unit y 1 is the list's bottom edge.
        startPoint = CGPoint(x: 0.5, y: 1)
        endPoint = CGPoint(x: 0.5, y: 0)
    }

    override init(layer: Any) { super.init(layer: layer) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// `scrolled` is how far the rows have moved up from their rest position, in points.
    func fit(_ bounds: CGRect, scrolled: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frame = bounds
        let height = max(bounds.height, 1)
        locations = Self.bottomStops.map { NSNumber(value: Double($0.height / height)) }
            + Self.topStops.map { NSNumber(value: Double(1 - $0.height / height)) }
        let topStrength = min(max(scrolled, 0) / Self.topStops[0].height, 1)
        colors = Self.bottomStops.map { NSColor.black.withAlphaComponent($0.alpha).cgColor }
            + Self.topStops.map { NSColor.black.withAlphaComponent(1 - (1 - $0.alpha) * topStrength).cgColor }
        CATransaction.commit()
    }
}

/// The list's overlay scroller: a thin rounded knob and no track. The scroll view still shows it while the list
/// scrolls and hides it after.
final class ListScroller: NSScroller {
    private static let knobWidth: CGFloat = 6
    private static let rightInset: CGFloat = 3
    private static let knobColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? .white.withAlphaComponent(0.4) : .black.withAlphaComponent(0.4)
    }

    override static var isCompatibleWithOverlayScrollers: Bool { true }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}

    override func drawKnob() {
        let knob = rect(for: .knob)
        let shape = NSRect(
            x: bounds.maxX - Self.rightInset - Self.knobWidth, y: knob.minY, width: Self.knobWidth, height: knob.height
        )
        Self.knobColor.setFill()
        NSBezierPath(roundedRect: shape, xRadius: Self.knobWidth / 2, yRadius: Self.knobWidth / 2).fill()
    }
}
