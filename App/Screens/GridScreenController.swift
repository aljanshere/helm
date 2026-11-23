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

/// A pushed screen of large text cells on tiles in rows of 8, one block per section, with a filter dropdown in the
/// header. The search field keeps focus, so the arrow keys reach the grid through `handle(_:)`.
final class GridScreenController: NSViewController, PushedScreen, HeaderCustomizing, NSCollectionViewDataSource,
    NSCollectionViewDelegate {
    static let columns = 8
    private static let log = Logger(subsystem: "com.aljan.helm", category: "grid")
    private static let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")

    let navigationTitle: String
    let icon: HelmCore.IconRef
    let searchPlaceholder: String
    private let filterButton = PickerButton(identifier: "helm.grid.filter")
    var headerAccessory: NSView { filterButton }
    /// The ⌘K sections for a cell, or for no cell; the first action is ↵. Read on every show, so a paste names the
    /// app that had the keyboard then.
    let actions: (GridCell?) -> [ActionSection]
    var primaryTitle: String? { primaryAction(on: selectedCell)?.title }
    /// Runs one of the cell's actions; returns whether it ran.
    var onAction: (GridCell, Action) -> Bool = { _, _ in false }
    /// The sections for a search and the dropdown's chosen value.
    private let sectionsForQuery: (String, String) -> [GridSection]
    private let scroll = NSScrollView()
    private let collection = GridCollectionView()
    private let emptyState = EmptyStateView()
    private var sections: [GridSection] = []
    private var query = ""
    private var position: GridPosition?

    /// The first of `filters` is the one the grid opens with.
    init(
        command: Command, placeholder: String, filters: [PickerOption<String>],
        actions: @escaping (GridCell?) -> [ActionSection], sections: @escaping (String, String) -> [GridSection]
    ) {
        navigationTitle = command.title
        icon = command.icon
        searchPlaceholder = placeholder
        self.actions = actions
        sectionsForQuery = sections
        super.init(nibName: nil, bundle: nil)
        filterButton.options = filters
        filterButton.selected = filters.first?.value ?? ""
        // The target's grid glyph is 14 points, 2 more than the shared trigger's [V helm-vm2].
        filterButton.iconConfiguration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        filterButton.onPick = { [unowned self] _ in filter(query) }
    }

    /// ⌘P opens and closes the filter.
    func openFilter() {
        filterButton.toggle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        collection.collectionViewLayout = GridLayout.make(columns: Self.columns)
        collection.register(GridCellItem.self, forItemWithIdentifier: GridCellItem.identifier)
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
        scroll.wantsLayer = true
        scroll.layer?.mask = ListFade()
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

    override func viewDidLayout() {
        super.viewDidLayout()
        fitFade()
    }

    private func fitFade() {
        (scroll.layer?.mask as? ListFade)?.fit(scroll.bounds, scrolled: scroll.contentView.bounds.minY)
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
        sections = sectionsForQuery(text, filterButton.selected)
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
            collection.displayIfNeeded()
            if let event = NSApp.currentEvent, event.type == .keyDown {
                let elapsed = (ProcessInfo.processInfo.systemUptime - event.timestamp) * 1000
                Self.perfLog.notice("grid_move_ms=\(elapsed, format: .fixed(precision: 2))")
            }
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
            (collection.item(at: path) as? GridCellItem)?.numberHint.show(number(at: path))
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
        fitFade()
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
        // A cell in its section's first row brings the section's title into view with it.
        if next.item < Self.columns, let header = collection.layoutAttributesForSupplementaryElement(
            ofKind: NSCollectionView.elementKindSectionHeader, at: IndexPath(item: 0, section: next.section)
        ) {
            collection.scrollToVisible(header.frame)
        }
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
        let item = collectionView.makeItem(withIdentifier: GridCellItem.identifier, for: indexPath)
        (item as? GridCellItem)?.configure(sections[indexPath.section].cells[indexPath.item])
        // A reused cell may still carry the number of the cell it showed before.
        (item as? GridCellItem)?.numberHint.show(number(at: indexPath), animated: false)
        return item
    }

    func collectionView(_ collectionView: NSCollectionView, viewForSupplementaryElementOfKind kind: String,
                        at indexPath: IndexPath) -> NSView {
        let header = collectionView.makeSupplementaryView(
            ofKind: kind, withIdentifier: GridHeader.identifier, for: indexPath
        )
        let section = sections[indexPath.section]
        (header as? GridHeader)?.configure(section.title, count: section.cells.count)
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
