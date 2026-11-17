import AppKit
import HelmCore

/// The root search list. Selection stays on item rows; the search field keeps key focus and drives it.
final class ResultsTableView: NSScrollView, NSTableViewDataSource, NSTableViewDelegate {
    private enum Row {
        case header(String, index: Int)
        case item(RootItem, index: Int)

        var item: RootItem? {
            guard case .item(let item, _) = self else { return nil }
            return item
        }
    }

    private let table = NSTableView()
    private var rows: [Row] = []
    private var runningBundleIDs: Set<String> = []
    var onSelectionChange: () -> Void = {}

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

    /// Replaces every row and selects the first item, then draws, so the caller can time the whole keystroke.
    func show(_ sections: [ResultSection], runningBundleIDs: Set<String>) {
        self.runningBundleIDs = runningBundleIDs
        rows = []
        var itemCount = 0
        for (sectionIndex, section) in sections.enumerated() {
            rows.append(.header(section.title, index: sectionIndex))
            for item in section.rows {
                rows.append(.item(item, index: itemCount))
                itemCount += 1
            }
        }
        table.reloadData()
        select(rows.firstIndex { $0.item != nil })
        displayIfNeeded()
    }

    func moveSelection(by offset: Int) {
        let items = rows.indices.filter { rows[$0].item != nil }
        guard let current = items.firstIndex(of: table.selectedRow) else { return }
        select(items[min(max(current + offset, 0), items.count - 1)])
    }

    /// ⌘↑ and ⌘↓ jump to the first row of the previous or next section, or to the list's first or last row at the ends.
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

    private func select(_ row: Int?) {
        guard let row else {
            table.deselectAll(nil)
            onSelectionChange()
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
        rows[row].item == nil ? Tokens.sectionHeaderHeight : Tokens.rowHeight
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        switch rows[row] {
        case .header(let title, let index):
            let view = tableView.makeView(withIdentifier: SectionHeaderView.reuseIdentifier, owner: nil)
                as? SectionHeaderView ?? SectionHeaderView()
            view.configure(title, index: index)
            return view
        case .item(let item, let index):
            let view = tableView.makeView(withIdentifier: ResultRowView.reuseIdentifier, owner: nil)
                as? ResultRowView ?? ResultRowView()
            let bundleID = if case .application(let app) = item.kind { app.bundleID } else { String?.none }
            view.configure(item, index: index, isRunning: bundleID.map(runningBundleIDs.contains) ?? false)
            return view
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        nil
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        rows[row].item != nil
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        onSelectionChange()
    }
}
