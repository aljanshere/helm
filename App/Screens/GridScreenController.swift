import AppKit
import HelmCore
import os

struct GridCell {
    let value: String
    let name: String
}

struct GridSection {
    let title: String
    let cells: [GridCell]
}

/// A pushed screen of large text cells in rows of 8, one block per section. The search field keeps focus, so the
/// arrow keys reach the grid through `handle(_:)`.
final class GridScreenController: NSViewController, PushedScreen, NSCollectionViewDataSource,
    NSCollectionViewDelegate {
    static let columns = 8
    private static let log = Logger(subsystem: "com.aljan.helm", category: "grid")
    private static let headerHeight = Tokens.sectionGapAbove + Tokens.sectionTitleHeight + Tokens.listPadding

    let navigationTitle: String
    let icon: HelmCore.IconRef
    /// The ⌘K sections for a cell, or for no cell; the first action is ↵. Read on every show, so a paste names the
    /// app that had the keyboard then.
    let actions: (GridCell?) -> [ActionSection]
    var primaryTitle: String? { primaryAction(on: selectedCell)?.title }
    /// Runs one of the cell's actions; returns whether it ran.
    var onAction: (GridCell, Action) -> Bool = { _, _ in false }
    private let sectionsForQuery: (String) -> [GridSection]
    private let scroll = NSScrollView()
    private let collection = GridCollectionView()
    private let emptyState = EmptyStateView()
    private var sections: [GridSection] = []
    private var query = ""
    private var position: GridPosition?

    init(
        command: Command, actions: @escaping (GridCell?) -> [ActionSection],
        sections: @escaping (String) -> [GridSection]
    ) {
        navigationTitle = command.title
        icon = command.icon
        self.actions = actions
        sectionsForQuery = sections
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        collection.collectionViewLayout = Self.layout()
        collection.register(GridItem.self, forItemWithIdentifier: GridItem.identifier)
        collection.register(
            GridHeader.self, forSupplementaryViewOfKind: NSCollectionView.elementKindSectionHeader,
            withIdentifier: GridHeader.identifier
        )
        collection.isSelectable = true
        collection.onClick = { [unowned self] path in clicked(path) }
        collection.backgroundColors = [.clear]
        collection.dataSource = self
        collection.delegate = self
        collection.setAccessibilityIdentifier("helm.grid")
        scroll.documentView = collection
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: Tokens.footerHeight + Tokens.listPadding, right: 0)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(contentScrolled), name: NSView.boundsDidChangeNotification,
            object: scroll.contentView
        )
        let container = NSView()
        for subview in [emptyState, scroll] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            emptyState.topAnchor.constraint(equalTo: container.topAnchor),
            emptyState.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: container.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: Tokens.listPadding),
            scroll.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -Tokens.listPadding)
        ])
        view = container
    }

    private static func layout() -> NSCollectionViewLayout {
        let fraction = 1 / CGFloat(columns)
        let item = NSCollectionLayoutItem(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(fraction), heightDimension: .fractionalHeight(1)
        ))
        let group = NSCollectionLayoutGroup.horizontal(layoutSize: NSCollectionLayoutSize(
            widthDimension: .fractionalWidth(1), heightDimension: .fractionalWidth(fraction)
        ), subitems: [item])
        let section = NSCollectionLayoutSection(group: group)
        section.boundarySupplementaryItems = [NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: NSCollectionLayoutSize(
                widthDimension: .fractionalWidth(1), heightDimension: .absolute(headerHeight)
            ),
            elementKind: NSCollectionView.elementKindSectionHeader, alignment: .top
        )]
        return NSCollectionViewCompositionalLayout(section: section)
    }

    /// Reads the cells again for the same search, such as after a pick changed Frequently Used, and keeps the selected
    /// cell when its section still lists it. A cell its section dropped hands the selection to the one that took its
    /// place.
    func refresh() {
        let kept = position.map { (title: sections[$0.section].title, value: cell(at: $0).value, item: $0.item) }
        filter(query)
        guard let kept, let section = sections.firstIndex(where: { $0.title == kept.title }),
              !sections[section].cells.isEmpty else { return }
        let cells = sections[section].cells
        let item = cells.firstIndex { $0.value == kept.value } ?? min(kept.item, cells.count - 1)
        select(GridPosition(section: section, item: item))
    }

    /// Selects the first cell, so ↵ right after typing acts on the best match.
    func filter(_ text: String) {
        loadViewIfNeeded()
        query = text
        sections = sectionsForQuery(text)
        collection.reloadData()
        let count = sections.reduce(0) { $0 + $1.cells.count }
        scroll.isHidden = count == 0
        emptyState.isHidden = count != 0
        let first = sections.firstIndex { !$0.cells.isEmpty }.map { GridPosition(section: $0, item: 0) }
        select(first)
        let firstValue = first.map(cell(at:))?.value ?? "none"
        Self.log.notice("grid.filtered cells=\(count) first=\(firstValue, privacy: .public)")
    }

    /// Arrow keys move the selection; ↵, ⌘↵, and ⇧⌘↵ go to `onAction` once per press. `gate` drops key repeat and a
    /// press that began before the panel showed, so a held ⇧⌘↵ never pastes again into the panel it shows again.
    func handle(_ shortcut: Shortcut, gate: AlertKeyGate) -> Bool {
        let moves: [Shortcut: GridPosition.Move] = [.previousCell: .left, .nextCell: .right, .previousRow: .rowAbove,
                                                    .nextRow: .rowBelow]
        if let move = moves[shortcut] {
            guard let position else { return false }
            let shown = shownRect
            let selected = collection.layoutAttributesForItem(at: IndexPath(item: position.item,
                                                                            section: position.section))
            let start = ListSelection.arrowStart(
                selectionShows: selected.map { shown.intersects($0.frame) } ?? false,
                visible: cells(fullyIn: shown), hovered: nil, down: [.right, .rowBelow].contains(move)
            )
            select(start ?? position.moved(move, counts: sections.map(\.cells.count), columns: Self.columns))
            return true
        }
        guard let position, [.primaryAction, .secondaryAction, .tertiaryAction].contains(shortcut),
              let action = action(for: ShortcutTable.keys(for: shortcut), on: cell(at: position)) else { return false }
        // A click on the footer pill also lands here, and `isARepeat` throws for a mouse event.
        if let event = NSApp.currentEvent, event.type == .keyDown,
           !gate.admits(pressedAt: event.timestamp, isRepeat: event.isARepeat) { return true }
        return onAction(cell(at: position), action)
    }

    var selectedCell: GridCell? { position.map(cell(at:)) }

    func action(for keys: KeyCombo?, on cell: GridCell) -> Action? {
        guard let keys else { return nil }
        return actions(cell).flatMap(\.actions).first { $0.shortcut == keys }
    }

    private func primaryAction(on cell: GridCell?) -> Action? {
        actions(cell).first?.actions.first
    }

    private func cell(at position: GridPosition) -> GridCell {
        sections[position.section].cells[position.item]
    }

    /// The grid's visible rect, less the inset the footer pills cover.
    private var shownRect: NSRect {
        var shown = scroll.documentVisibleRect
        shown.size.height -= scroll.contentInsets.bottom
        return shown
    }

    /// In reading order.
    private func cells(fullyIn rect: NSRect) -> [GridPosition] {
        collection.indexPathsForVisibleItems()
            .filter { path in
                guard let frame = collection.layoutAttributesForItem(at: path)?.frame else { return false }
                return ListSelection.showsFully(frame, in: rect)
            }
            .sorted()
            .map { GridPosition(section: $0.section, item: $0.item) }
    }

    /// The cells ⌘1 to ⌘9 run: the first nine, counted from the top of the grid in reading order.
    private var numberedCells: [GridPosition] {
        Array(sections.enumerated().lazy.flatMap { section, cells in
            cells.cells.indices.lazy.map { GridPosition(section: section, item: $0) }
        }.prefix(9))
    }

    /// ⌘1 to ⌘9: selects the cell with that number, counted from the top. Returns false when there is none.
    func select(number: Int) -> Bool {
        let numbered = numberedCells
        guard numbered.indices.contains(number - 1) else { return false }
        select(numbered[number - 1])
        return true
    }

    /// While ⌘ is held alone, each numbered cell that shows fully above the footer carries its number.
    var showsNumbers = false {
        didSet {
            guard showsNumbers != oldValue else { return }
            updateNumbers()
        }
    }

    private func updateNumbers() {
        for path in collection.indexPathsForVisibleItems() {
            (collection.item(at: path) as? GridItem)?.numberHint.show(number(at: path))
        }
    }

    /// A cell in the gap above the footer pills still shows whole, so only the pills' strip hides a number.
    private func number(at path: IndexPath) -> Int? {
        var shown = shownRect
        shown.size.height += Tokens.listPadding
        guard showsNumbers, let frame = collection.layoutAttributesForItem(at: path)?.frame,
              ListSelection.showsFully(frame, in: shown) else { return nil }
        return numberedCells.firstIndex(of: GridPosition(section: path.section, item: path.item)).map { $0 + 1 }
    }

    @objc private func contentScrolled() {
        if showsNumbers { updateNumbers() }
    }

    /// A click selects the cell and runs ↵ on it.
    private func clicked(_ path: IndexPath) {
        let position = GridPosition(section: path.section, item: path.item)
        select(position)
        let cell = cell(at: position)
        guard let action = primaryAction(on: cell) else { return }
        _ = onAction(cell, action)
    }

    private func select(_ next: GridPosition?) {
        position = next
        guard let next else {
            collection.selectionIndexPaths = []
            return
        }
        let path = IndexPath(item: next.item, section: next.section)
        collection.selectionIndexPaths = [path]
        collection.scrollToItems(at: [path], scrollPosition: .nearestHorizontalEdge)
        Self.log.notice("""
            grid.selected section=\(next.section) item=\(next.item) value=\(self.cell(at: next).value, privacy: .public)
            """)
    }

    func numberOfSections(in collectionView: NSCollectionView) -> Int {
        sections.count
    }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        sections[section].cells.count
    }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath)
        -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier: GridItem.identifier, for: indexPath)
        (item as? GridItem)?.configure(sections[indexPath.section].cells[indexPath.item])
        // A reused cell may still carry the number of the cell it showed before.
        (item as? GridItem)?.numberHint.show(number(at: indexPath), animated: false)
        return item
    }

    func collectionView(_ collectionView: NSCollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> NSView {
        let header = collectionView.makeSupplementaryView(
            ofKind: kind, withIdentifier: GridHeader.identifier, for: indexPath
        )
        (header as? GridHeader)?.configure(sections[indexPath.section].title)
        return header
    }

    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
        guard let path = indexPaths.first else { return }
        select(GridPosition(section: path.section, item: path.item))
    }
}

extension PanelController {
    func handleOnGrid(_ shortcut: Shortcut) -> Bool {
        (navigation.top?.content as? GridScreenController)?.handle(shortcut, gate: AlertKeyGate(shownAt: panel.shownAt))
            ?? false
    }

    /// ⌘K on a grid lists the selected cell's actions; nil off a grid or with no cell selected.
    var gridActionSections: [ActionSection]? {
        guard let grid = navigation.top?.content as? GridScreenController, let cell = grid.selectedCell
        else { return nil }
        return grid.actions(cell)
    }

    /// Runs a ⌘K action on the selected cell, which ⌘K cannot change, and closes ⌘K first, as a paste hides the panel.
    /// Returns false when `action` is no action of the grid on top.
    func runOnGrid(_ action: Action) -> Bool {
        guard let grid = navigation.top?.content as? GridScreenController, let cell = grid.selectedCell,
              let current = grid.actions(cell).flatMap(\.actions).first(where: { $0.id == action.id })
        else { return false }
        closeActionPanel()
        return grid.onAction(cell, current)
    }

    func runOnGrid(_ keys: KeyCombo?) -> Bool {
        guard let grid = navigation.top?.content as? GridScreenController, let cell = grid.selectedCell,
              let action = grid.action(for: keys, on: cell)
        else { return false }
        return runOnGrid(action)
    }
}

/// Clicks leave the search field focused.
private final class GridCollectionView: NSCollectionView {
    var onClick: (IndexPath) -> Void = { _ in }

    override var acceptsFirstResponder: Bool { false }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        // A double click runs one action: its second press would run the cell the first one put under the pointer.
        guard event.clickCount < 2, let path = indexPathForItem(at: convert(event.locationInWindow, from: nil)) else {
            return
        }
        onClick(path)
    }
}

private final class GridItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("helm.grid.cell")

    private let label = NSTextField(labelWithString: "")
    let numberHint = NumberHint()

    override func loadView() {
        let cellView = GridCellView()
        label.font = .systemFont(ofSize: 32)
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

private final class GridCellView: NSView {
    var isSelected = false {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isSelected else { return }
        Tokens.selection10.setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: Tokens.rowRadius, yRadius: Tokens.rowRadius)
            .fill()
    }
}
