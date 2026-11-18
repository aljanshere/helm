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
    let primaryTitle: String
    /// Runs the action key on the selected cell; returns whether the key belonged to an action.
    var onAction: (GridCell, Shortcut) -> Bool = { _, _ in false }
    private let sectionsForQuery: (String) -> [GridSection]
    private let scroll = NSScrollView()
    private let collection = GridCollectionView()
    private let emptyState = EmptyStateView()
    private var sections: [GridSection] = []
    private var position: GridPosition?

    init(command: Command, primaryTitle: String, sections: @escaping (String) -> [GridSection]) {
        navigationTitle = command.title
        icon = command.icon
        self.primaryTitle = primaryTitle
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

    /// Selects the first cell, so ↵ right after typing acts on the best match.
    func filter(_ text: String) {
        loadViewIfNeeded()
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
            select(position.moved(move, counts: sections.map(\.cells.count), columns: Self.columns))
            return true
        }
        guard let position, [.primaryAction, .secondaryAction, .tertiaryAction].contains(shortcut) else { return false }
        guard let event = NSApp.currentEvent, gate.admits(pressedAt: event.timestamp, isRepeat: event.isARepeat)
        else { return true }
        return onAction(cell(at: position), shortcut)
    }

    private func cell(at position: GridPosition) -> GridCell {
        sections[position.section].cells[position.item]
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
}

/// Clicks select a cell but leave the search field focused.
private final class GridCollectionView: NSCollectionView {
    override var acceptsFirstResponder: Bool { false }
}

private final class GridItem: NSCollectionViewItem {
    static let identifier = NSUserInterfaceItemIdentifier("helm.grid.cell")

    private let label = NSTextField(labelWithString: "")

    override func loadView() {
        let cellView = GridCellView()
        label.font = .systemFont(ofSize: 32)
        label.textColor = Tokens.textPrimary
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        cellView.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: cellView.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: cellView.centerYAnchor)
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

private final class GridHeader: NSView, NSCollectionViewElement {
    static let identifier = NSUserInterfaceItemIdentifier("helm.grid.header")

    private let title = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        title.translatesAutoresizingMaskIntoConstraints = false
        addSubview(title)
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            title.centerYAnchor.constraint(
                equalTo: topAnchor, constant: Tokens.sectionGapAbove + Tokens.sectionTitleHeight / 2
            )
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ text: String) {
        title.attributedStringValue = NSAttributedString(string: text, attributes: Tokens.sectionText)
    }
}
