import AppKit
import HelmCore

final class ResultsTableView: NSScrollView, NSTableViewDataSource, NSTableViewDelegate {
    private enum Row {
        case header(String, SectionKind)
        case item(RootItem)

        var item: RootItem? { if case .item(let item) = self { item } else { nil } }

        /// Rows of one shape share a row view class and a height, so one view can show either.
        var shape: RowShape {
            switch item?.kind {
            case nil: .header
            case .calculator, .translation: .calculator
            case .color: .color
            default: .result
            }
        }
    }

    private enum RowShape { case header, calculator, color, result }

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
    /// A click on a row selects it, then runs this as ↵ would.
    var onClick: () -> Void = {}
    private var isReloading = false
    /// The row a reload selected, which the next layout scrolls into view.
    private var rowToReveal: Int?
    /// The kept row a reload moved, and its old distance from the list's top, which the next layout scrolls back to.
    private var rowToPin: (row: Int, offset: CGFloat)?
    /// A screen sets only `holdsLeftRows` here; the list drives the rest.
    var selection = ListSelection()
    /// The one row under the pointer. Rows never track the pointer themselves: a row that scrolls or hides away
    /// from under a still pointer gets no exit event, which left several rows lit at once.
    private var hoveredRow: Int? {
        didSet {
            guard hoveredRow != oldValue else { return }
            for row in [oldValue, hoveredRow].compactMap(\.self) where row < table.numberOfRows {
                (table.rowView(atRow: row, makeIfNecessary: false) as? ListRowView)?.isHovered = row == hoveredRow
            }
        }
    }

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
        // The first section title reaches above the first row into the list's top padding, outside the table.
        table.clipsToBounds = false
        table.refusesFirstResponder = true
        table.allowsEmptySelection = false
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityIdentifier("helm.results")
        table.target = self
        table.action = #selector(rowClicked)
        documentView = table
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(contentScrolled), name: NSView.boundsDidChangeNotification, object: contentView
        )
        drawsBackground = false
        setUpChrome()
    }

    override func layout() {
        super.layout()
        if let row = rowToReveal {
            rowToReveal = nil
            reveal(row)
        }
        if let (row, offset) = rowToPin {
            rowToPin = nil
            let bottom = max(table.frame.height - contentView.bounds.height, 0)
            contentView.scroll(to: NSPoint(x: 0, y: min(max(table.rect(ofRow: row).minY - offset, 0), bottom)))
            reflectScrolledClipView(contentView)
        }
        fitFade()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The rows span the list's full width: with a mouse attached, macOS switches scroll views to legacy scrollers,
    /// which would reserve a column on the right. `init` sets the style too, because a list built after that switch
    /// starts out legacy, and its overlay scroller then never shows.
    override var scrollerStyle: NSScroller.Style {
        get { super.scrollerStyle }
        // swiftlint:disable:next unused_setter_value
        set { super.scrollerStyle = .overlay }
    }

    var selectedItem: RootItem? {
        rows.indices.contains(table.selectedRow) ? rows[table.selectedRow].item : nil
    }

    /// The row to keep when the rows change under the same search. Nil while the selection follows the top row.
    var pickedItem: ItemID? { selection.picked }

    /// Selects `kept` when it is listed, else the top row.
    func show(_ sections: [ResultSection], keeping kept: ItemID? = nil) {
        let before = selectedItem?.id
        let old = rows
        let keptOffset = rows.firstIndex { kept != nil && $0.item?.id == kept }
            .map { table.rect(ofRow: $0).minY - contentView.bounds.minY }
        rows = sections.flatMap { [.header($0.title, $0.kind)] + $0.rows.map(Row.item) }
        // Replacing rows can move the selection to the first row before the kept item is selected again, so the
        // update reports one change at the end, and only for another item.
        isReloading = true
        hoveredRow = nil
        // A re-added row view costs a full layout, so only the rows between the shapes both ends share are replaced. A
        // row with no view keeps its old Accessibility row in NSTableView, so those are replaced too (2.5 ms for 700).
        let (removed, inserted) = RowDiff.replaced(old.map(\.shape), rows.map(\.shape))
        table.replaceRows(IndexSet(integersIn: removed), with: IndexSet(integersIn: inserted))
        var stale = IndexSet(integersIn: rows.indices).subtracting(IndexSet(integersIn: inserted))
        table.enumerateAvailableRowViews { view, row in if stale.remove(row) != nil { fill(view, row: row) } }
        table.replaceRows(stale, with: stale)
        let shown = selection.show(rows.compactMap(\.item?.id), keeping: kept)
        select(rows.firstIndex { shown != nil && $0.item?.id == shown })
        // Rows that land above a kept row would push it down under the pointer, so it keeps its place on screen.
        if let keptOffset, shown == kept, let row = rowToReveal {
            rowToReveal = nil
            rowToPin = (row, keptOffset)
        }
        isReloading = false
        if showsNumbers { updateNumbers() }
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
        guard !items.isEmpty else { return }
        // A held selection can leave no row selected; an arrow then starts like one from a row scrolled out of view.
        let current = items.firstIndex(of: table.selectedRow)
        let hovered = hoveredRow
        // The key takes over from the pointer, so the hover goes before the selection scrolls under a still pointer.
        hoveredRow = nil
        let shown = shownRect
        let start = ListSelection.arrowStart(
            selectionShows: selectionShows,
            visible: items.filter { ListSelection.showsFully(table.rect(ofRow: $0), in: shown) }, hovered: hovered,
            down: offset > 0
        )
        select(start ?? current.map { items[min(max($0 + offset, 0), items.count - 1)] } ?? items[0])
    }

    /// While ⌘ is held alone, each numbered row that shows fully above the footer carries its number.
    var showsNumbers = false {
        didSet { if showsNumbers != oldValue { updateNumbers() } }
    }

    /// The table's visible rect, less the insets the header gap and footer pills cover.
    private var shownRect: NSRect {
        var shown = contentView.documentVisibleRect
        shown.origin.y += contentInsets.top
        shown.size.height -= contentInsets.top + contentInsets.bottom
        return shown
    }

    /// A double click runs one action: its second press would run the first row of the screen the first one pushed.
    @objc private func rowClicked() {
        let row = table.clickedRow
        guard (NSApp.currentEvent?.clickCount ?? 1) < 2, rows.indices.contains(row), rows[row].item != nil else {
            return
        }
        select(row)
        onClick()
    }

    /// Only a real pointer move lights a row. AppKit also sends an enter event when the list shows or grows under a
    /// still pointer, which lit a second row beside the selection.
    override func mouseMoved(with event: NSEvent) { updateHover() }

    override func mouseExited(with event: NSEvent) { hoveredRow = nil; hoverGear(nil) }

    override func scrollWheel(with event: NSEvent) {
        super.scrollWheel(with: event)
        updateHover()
    }

    /// Smooth and momentum scrolling move the rows after the wheel event, so the hover follows each bounds change
    /// while the pointer hovers the list.
    @objc private func contentScrolled() {
        fitFade()
        if hoveredRow != nil { updateHover() }
        if showsNumbers { updateNumbers() }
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
    @objc private func windowResignedKey() { hoveredRow = nil }

    private func updateHover() {
        guard let window else { return }
        let location = window.mouseLocationOutsideOfEventStream
        // The footer pills float over the list, and the list still tracks the pointer under them.
        let hit = window.contentView?.hitTest(location)
        hoverGear(hit)
        let row = hit?.isDescendant(of: table) == true ? table.row(at: table.convert(location, from: nil)) : -1
        hoveredRow = rows.indices.contains(row) && rows[row].item != nil ? row : nil
    }

    /// Returns false when `item` is not among the rows.
    func select(_ item: ItemID) -> Bool {
        guard let row = rows.firstIndex(where: { $0.item?.id == item }) else { return false }
        select(row)
        return true
    }

    private func select(_ row: Int?) {
        rowToReveal = nil
        guard let row else {
            // deselectAll does nothing while empty selection is off, and a held selection can leave rows unselected.
            table.allowsEmptySelection = true
            table.deselectAll(nil)
            table.allowsEmptySelection = false
            if !isReloading { onSelectionChange() }
            return
        }
        table.selectRowIndexes([row], byExtendingSelection: false)
        guard !isReloading else {
            // Until the next layout a reloaded list can still have its old height, or none before its first layout,
            // and a scroll worked out against that height leaves the rows off the list's top once the height updates.
            rowToReveal = row
            needsLayout = true
            return
        }
        reveal(row)
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let view: NSTableRowView = switch rows[row].shape {
        case .header: spareHeaders.popLast() ?? SectionHeaderView()
        case .calculator: spareCalculatorRows.popLast() ?? CalculatorRowView()
        case .color: colorRow
        case .result: spareRows.popLast() ?? ResultRowView()
        }
        fill(view, row: row)
        return view
    }

    // NSTableView drops removed row views instead of recycling them, and a new row costs a full layout.
    func tableView(_ tableView: NSTableView, didRemove rowView: NSTableRowView, forRow row: Int) {
        if let view = rowView as? ResultRowView { spareRows.append(view) }
        if let view = rowView as? SectionHeaderView { spareHeaders.append(view) }
        if let view = rowView as? CalculatorRowView { spareCalculatorRows.append(view) }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? { nil }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { rows[row].item != nil }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isReloading else { return }
        selection.userMoved(to: selectedItem?.id)
        onSelectionChange()
    }
}

extension ResultsTableView {
    /// Leaves the rows where they are after `show`, instead of scrolling the selected row into view or back in place.
    func keepScrollPosition() { (rowToReveal, rowToPin) = (nil, nil) }

    /// Whether a row is selected and any part of it shows above the footer.
    var selectionShows: Bool {
        table.selectedRow >= 0 && shownRect.intersects(table.rect(ofRow: table.selectedRow))
    }

    /// See `ListSelection.hold`. Later `show` calls must pass `pickedItem` as `kept`.
    func hold(_ item: ItemID) { selection.hold(item) }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        switch rows[row].item?.kind {
        case nil where row == 0: SectionHeaderView.firstHeight
        case nil: Tokens.sectionHeaderHeight
        case .calculator, .translation: CalculatorRowView.height
        case .color: ColorRowView.height
        default: Tokens.rowHeight
        }
    }

    /// `view` is of the row's shape.
    private func fill(_ view: NSTableRowView, row: Int) {
        switch rows[row] {
        case .header(let title, let kind):
            let isFallback = if case .fallback = kind { true } else { false }
            (view as? SectionHeaderView)?.configure(title, showsSettings: isFallback)
        case .item(let item):
            switch (item.kind, view) {
            case (.calculator(let result), let view as CalculatorRowView):
                view.configure(expression: item.title, result: result)
            case (.translation(let card), let view as CalculatorRowView):
                view.configure(card)
            case (.color(let color), let view as ColorRowView):
                view.configure(color)
            case (_, let view as ResultRowView):
                view.configure(item, preferences: preferences[item.id])
                view.showsRunning = isRunning(item)
            default: break
            }
            (view as? ListRowView)?.isHovered = row == hoveredRow
        }
        // A reused row may still carry the number of the row it showed before.
        (view as? NumberHinting)?.numberHint.show(number(ofRow: row, in: numberedRows), animated: false)
    }

    /// Selects the top row, which the selection then follows as the rows change.
    func selectTopRow() {
        select(rows.firstIndex { $0.item != nil })
        selection.userMoved(to: nil)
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

    private func reveal(_ row: Int) {
        table.scrollRowToVisible(rows[row - 1].item == nil ? row - 1 : row)
        table.scrollRowToVisible(row)
    }

    /// The rows ⌘1 to ⌘9 run: the first nine results, counted from the top of the list, headers skipped.
    private var numberedRows: [Int] {
        Array(rows.indices.lazy.filter { self.rows[$0].item != nil }.prefix(9))
    }

    /// ⌘1 to ⌘9: selects the result with that number, counted from the top. Returns false when there is none.
    func select(number: Int) -> Bool {
        let numbered = numberedRows
        guard numbered.indices.contains(number - 1) else { return false }
        select(numbered[number - 1])
        return true
    }

    private func updateNumbers() {
        let numbered = numberedRows
        table.enumerateAvailableRowViews { view, row in
            (view as? NumberHinting)?.numberHint.show(number(ofRow: row, in: numbered))
        }
    }

    /// A row in the gap above the footer pills still shows whole, so only the pills' strip hides a number.
    private func number(ofRow row: Int, in numbered: [Int]) -> Int? {
        var shown = shownRect
        shown.size.height += Tokens.listPadding
        guard showsNumbers, ListSelection.showsFully(table.rect(ofRow: row), in: shown) else { return nil }
        return numbered.firstIndex(of: row).map { $0 + 1 }
    }
}
