import AppKit

/// Clicks leave the search field focused.
final class GridCollectionView: NSCollectionView {
    var onClick: (IndexPath) -> Void = { _ in }
    /// The one cell under the pointer. Cells never track the pointer themselves, for the reason `ResultsTableView`
    /// gives for its rows.
    var hoveredPath: IndexPath? {
        didSet {
            guard hoveredPath != oldValue else { return }
            for path in [oldValue, hoveredPath].compactMap(\.self) {
                (item(at: path) as? GridCellItem)?.isHovered = path == hoveredPath
            }
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var acceptsFirstResponder: Bool { false }

    override func reloadData() {
        hoveredPath = nil
        super.reloadData()
    }

    override func mouseMoved(with event: NSEvent) {
        updateHover()
    }

    override func mouseExited(with event: NSEvent) {
        hoveredPath = nil
    }

    override func scrollWheel(with event: NSEvent) {
        super.scrollWheel(with: event)
        updateHover()
    }

    /// Called as the grid scrolls, so the hover follows the cells that move under a still pointer.
    func updateHover() {
        guard let window else { return }
        let location = window.mouseLocationOutsideOfEventStream
        // The footer pills float over the grid, and the grid still tracks the pointer under them.
        guard let hit = window.contentView?.hitTest(location), hit.isDescendant(of: self) else {
            hoveredPath = nil
            return
        }
        hoveredPath = indexPathForItem(at: convert(location, from: nil))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        guard let window else { return }
        NotificationCenter.default.addObserver(
            self, selector: #selector(windowResignedKey), name: NSWindow.didResignKeyNotification, object: window
        )
    }

    /// A hidden panel gets no exit event, so the hover would still show when the panel opens again.
    @objc private func windowResignedKey() {
        hoveredPath = nil
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        // A double click runs one action: its second press would run the cell the first one put under the pointer.
        guard event.clickCount < 2, let path = indexPathForItem(at: convert(event.locationInWindow, from: nil)) else {
            return
        }
        onClick(path)
    }
}
