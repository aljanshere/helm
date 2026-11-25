import AppKit
import HelmCore

/// Search Chats, then Recent and Archive. A click on Archive shows or hides the archived chats.
final class ChatSidebarController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate,
    NSMenuDelegate {
    var onSelect: (ChatID) -> Void = { _ in }
    var onAction: (AIChatAction, ChatID) -> Void = { _, _ in }
    var actions: (ChatID) -> [ActionSection] = { _ in [] }
    private let search = NSSearchField()
    private let table = NSTableView()
    private var chats: [ChatThread] = []
    private var selected: ChatID?
    private var showsArchive = false
    private var rows: [ChatSidebar.Row] = []
    private static let rowHeight: CGFloat = 32
    /// One hovered row for the whole list, as in `ResultsTableView`.
    private var hoveredRow: Int? {
        didSet {
            guard hoveredRow != oldValue else { return }
            for row in [oldValue, hoveredRow].compactMap(\.self) where row < table.numberOfRows {
                (table.rowView(atRow: row, makeIfNecessary: false) as? ListRowView)?.isHovered = row == hoveredRow
            }
        }
    }

    override func loadView() {
        let content = NSView()
        search.placeholderString = "Search chats"
        search.delegate = self
        search.isBezeled = false
        search.drawsBackground = false
        search.setAccessibilityIdentifier("helm.ai.search")
        // Without a bezel the cell edits its text over its own magnifier, so the magnifier is a view beside it.
        (search.cell as? NSSearchFieldCell)?.searchButtonCell = nil
        search.focusRingType = .none
        let magnifier = SymbolImageView()
        magnifier.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        magnifier.contentTintColor = Tokens.textSecondary
        let row = NSStackView(views: [magnifier, search])
        row.spacing = 6
        row.edgeInsets = NSEdgeInsets(top: 0, left: 2, bottom: 0, right: 2)
        let searchBox = FieldBox(row, radius: Tokens.fieldHeight / 2)
        configureTable()
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
        for subview in [searchBox, scroll] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            searchBox.topAnchor.constraint(equalTo: content.safeAreaLayoutGuide.topAnchor, constant: 12),
            searchBox.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Tokens.listPadding),
            searchBox.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Tokens.listPadding),
            scroll.topAnchor.constraint(equalTo: searchBox.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Tokens.listPadding),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Tokens.listPadding),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        view = content
    }

    /// The launcher's row fills, not the source list's, so the sidebar shares the panel's selection and hover.
    private func configureTable() {
        table.addTableColumn(NSTableColumn(identifier: .init("chat")))
        table.headerView = nil
        table.style = .plain
        table.selectionHighlightStyle = .none
        table.backgroundColor = .clear
        table.intercellSpacing = .zero
        table.rowHeight = Self.rowHeight
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked)
        table.setAccessibilityIdentifier("helm.ai.chats")
        let menu = NSMenu()
        menu.delegate = self
        table.menu = menu
    }

    var keyViews: [NSView] { [search, table] }

    func show(_ chats: [ChatThread], selected: ChatID?) {
        self.chats = chats
        self.selected = selected
        if chats.first(where: { $0.id == selected })?.isArchived == true { showsArchive = true }
        reload()
    }

    private func reload() {
        loadViewIfNeeded()
        rows = ChatSidebar(chats: chats, search: search.stringValue, showsArchive: showsArchive).rows
        hoveredRow = nil
        table.reloadData()
        guard let row = rows.firstIndex(of: .chat(selected ?? ChatID(""))) else {
            table.deselectAll(nil)
            return
        }
        table.selectRowIndexes([row], byExtendingSelection: false)
    }

    func controlTextDidChange(_ notification: Notification) {
        reload()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        textView.window?.moveFocus(for: selector) ?? false
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let title: NSTextField
        let icon = NSImageView()
        switch rows[row] {
        case .section(let name):
            // Date sections are small plain labels, as the launcher's section titles; Recent and Archive carry an
            // icon at row size, as the toggles they head.
            let symbol = ["Recent": "bubble.left", "Archive": "archivebox"][name]
            title = NSTextField(labelWithString: name)
            title.font = Tokens.inter(size: symbol == nil ? 11 : 13, weight: 400)
            title.textColor = Tokens.textSecondary
            icon.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
            icon.contentTintColor = Tokens.textSecondary
        case .chat(let id):
            title = NSTextField(labelWithString: chats.first { $0.id == id }?.title ?? "")
            title.font = Tokens.inter(size: 13, weight: 400)
            title.textColor = Tokens.textPrimary
        case .noChats:
            title = NSTextField(labelWithString: "No Chats")
            title.font = Tokens.inter(size: 13, weight: 400)
            title.textColor = Tokens.textSecondary
        }
        title.lineBreakMode = .byTruncatingTail
        for subview in [icon, title] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(subview)
        }
        cell.textField = title
        let hasIcon = icon.image != nil
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: Tokens.rowPadding + 5),
            icon.centerYAnchor.constraint(equalTo: title.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: hasIcon ? 16 : 0),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: hasIcon ? 8 : 0),
            title.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
            title.centerYAnchor.constraint(equalTo: cell.bottomAnchor, constant: -Self.rowHeight / 2)
        ])
        return cell
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let view = ListRowView()
        if rows[row] == .section("Archive") { view.fillTopInset = Self.archiveGap }
        return view
    }

    /// Archive sits 10 points further down than a row, apart from the chats above it.
    private static let archiveGap: CGFloat = 10

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        rows[row] == .section("Archive") ? Self.rowHeight + Self.archiveGap : Self.rowHeight
    }

    /// Only a real pointer move lights a row, as in `ResultsTableView`: the window can show under a still pointer.
    override func mouseMoved(with event: NSEvent) {
        updateHover(event)
    }

    override func mouseExited(with event: NSEvent) {
        hoveredRow = nil
    }

    /// Chat rows and the Archive toggle light up under the pointer, as only they take a click.
    private func updateHover(_ event: NSEvent) {
        let row = row(at: event.locationInWindow)
        switch row.map({ rows[$0] }) {
        case .chat, .section("Archive"): hoveredRow = row
        default: hoveredRow = nil
        }
    }

    /// The row under a window point. The gap above Archive draws no fill, so it belongs to no row.
    private func row(at locationInWindow: NSPoint) -> Int? {
        let point = table.convert(locationInWindow, from: nil)
        let row = table.row(at: point)
        guard rows.indices.contains(row) else { return nil }
        if rows[row] == .section("Archive"), point.y < table.rect(ofRow: row).minY + Self.archiveGap { return nil }
        return row
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        guard case .chat = rows[row] else { return false }
        return true
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard rows.indices.contains(table.selectedRow), case .chat(let id) = rows[table.selectedRow], id != selected
        else { return }
        selected = id
        onSelect(id)
    }

    @objc private func clicked() {
        guard let event = NSApp.currentEvent, let row = row(at: event.locationInWindow), row == table.clickedRow,
              rows[row] == .section("Archive") else { return }
        showsArchive.toggle()
        reload()
    }

    /// The context menu lists the chat actions of ⌘K for the clicked chat.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard rows.indices.contains(table.clickedRow), case .chat(let id) = rows[table.clickedRow] else { return }
        for action in actions(id).last?.actions ?? [] {
            let item = NSMenuItem(title: action.title, action: #selector(menuPicked(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = action.id
            menu.addItem(item)
        }
    }

    @objc private func menuPicked(_ item: NSMenuItem) {
        guard rows.indices.contains(table.clickedRow), case .chat(let id) = rows[table.clickedRow],
              let raw = item.representedObject as? String, let action = AIChatAction(rawValue: raw) else { return }
        onAction(action, id)
    }
}
