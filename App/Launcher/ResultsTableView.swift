import AppKit
import HelmCore

final class ResultsTableView: NSScrollView, NSTableViewDataSource, NSTableViewDelegate {
    private enum Row {
        case header(String)
        case item(RootItem)

        var item: RootItem? {
            guard case .item(let item) = self else { return nil }
            return item
        }
    }

    private let table = NSTableView()
    private var rows: [Row] = []
    private var runningBundleIDs: Set<String> = []
    var preferences: [ItemID: ItemPreferences] = [:]
    private var spareRows: [ResultRowView] = []
    private var spareHeaders: [SectionHeaderView] = []
    private var spareCalculatorRows: [CalculatorRowView] = []
    /// Root search shows at most one Color row, so one view serves every query.
    private lazy var colorRow = ColorRowView()
    var onSelectionChange: () -> Void = {}
    private var isReloading = false
    private var selection = ListSelection()

    init() {
        super.init(frame: .zero)
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("main"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.intercellSpacing = .zero
        table.selectionHighlightStyle = .none
        table.backgroundColor = .clear
        table.refusesFirstResponder = true
        table.allowsEmptySelection = false
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityIdentifier("helm.results")
        documentView = table
        drawsBackground = false
        hasVerticalScroller = true
        scrollerStyle = .overlay
        automaticallyAdjustsContentInsets = false
        contentInsets = NSEdgeInsets(
            top: Tokens.listPadding, left: 0, bottom: Tokens.footerHeight + Tokens.listPadding, right: 0
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var selectedItem: RootItem? {
        rows.indices.contains(table.selectedRow) ? rows[table.selectedRow].item : nil
    }

    /// The row to keep when the rows change under the same search. Nil while the selection follows the top row.
    var pickedItem: ItemID? { selection.picked }

    /// Selects `kept` when it is listed, else the top row.
    func show(_ sections: [ResultSection], keeping kept: ItemID? = nil) {
        let before = selectedItem?.id
        rows = sections.flatMap { [.header($0.title)] + $0.rows.map(Row.item) }
        // reloadData can move the selection to the first row before the kept item is selected again, so the reload
        // reports one change at the end, and only for another item.
        isReloading = true
        table.reloadData()
        let shown = selection.show(rows.compactMap(\.item?.id), keeping: kept)
        select(rows.firstIndex { shown != nil && $0.item?.id == shown })
        isReloading = false
        if selectedItem?.id != before { onSelectionChange() }
    }

    func updateRunning(_ bundleIDs: Set<String>) {
        runningBundleIDs = bundleIDs
        table.enumerateAvailableRowViews { view, row in
            guard let view = view as? ResultRowView, let item = rows[row].item else { return }
            view.showsRunning = isRunning(item)
        }
    }

    private func isRunning(_ item: RootItem) -> Bool {
        guard case .application(let app) = item.kind, let bundleID = app.bundleID else { return false }
        return runningBundleIDs.contains(bundleID)
    }

    func moveSelection(by offset: Int) {
        let items = rows.indices.filter { rows[$0].item != nil }
        guard let current = items.firstIndex(of: table.selectedRow) else { return }
        select(items[min(max(current + offset, 0), items.count - 1)])
    }

    func moveSection(by offset: Int) {
        let sectionStarts = rows.indices.filter { rows[$0].item != nil && rows[$0 - 1].item == nil }
        guard let current = sectionStarts.lastIndex(where: { $0 <= table.selectedRow }) else { return }
        let target = current + offset
        if sectionStarts.indices.contains(target) {
            select(sectionStarts[target])
        } else {
            select(offset > 0 ? rows.lastIndex { $0.item != nil } : sectionStarts.first)
        }
    }

    /// Returns false when `item` is not among the rows.
    func select(_ item: ItemID) -> Bool {
        guard let row = rows.firstIndex(where: { $0.item?.id == item }) else { return false }
        select(row)
        return true
    }

    private func select(_ row: Int?) {
        guard let row else {
            table.deselectAll(nil)
            if !isReloading { onSelectionChange() }
            return
        }
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(rows[row - 1].item == nil ? row - 1 : row)
        table.scrollRowToVisible(row)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        switch rows[row].item?.kind {
        case nil: Tokens.sectionHeaderHeight
        case .calculator: CalculatorRowView.height
        case .color: ColorRowView.height
        default: Tokens.rowHeight
        }
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        switch rows[row] {
        case .header(let title):
            let view = spareHeaders.popLast() ?? SectionHeaderView()
            view.configure(title)
            return view
        case .item(let item):
            if case .calculator(let result) = item.kind {
                let view = spareCalculatorRows.popLast() ?? CalculatorRowView()
                view.configure(expression: item.title, result: result)
                return view
            }
            if case .color(let color) = item.kind {
                colorRow.configure(color)
                return colorRow
            }
            let view = spareRows.popLast() ?? ResultRowView()
            view.configure(item, preferences: preferences[item.id])
            view.showsRunning = isRunning(item)
            return view
        }
    }

    // NSTableView drops row views on reloadData instead of recycling them, and a new row costs a full layout.
    func tableView(_ tableView: NSTableView, didRemove rowView: NSTableRowView, forRow row: Int) {
        if let view = rowView as? ResultRowView { spareRows.append(view) }
        if let view = rowView as? SectionHeaderView { spareHeaders.append(view) }
        if let view = rowView as? CalculatorRowView { spareCalculatorRows.append(view) }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        nil
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        rows[row].item != nil
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isReloading else { return }
        selection.userMoved(to: selectedItem?.id)
        onSelectionChange()
    }
}
