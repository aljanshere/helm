import AppKit
import HelmCore

/// The Edit Dock screen: the dock's items in order, then every other root item by title.
final class DockEditorScreen: ListScreenController {
    static let command = CommandID("helm.edit-dock")

    private let dockIDs: () -> [ItemID]

    init(dockIDs: @escaping () -> [ItemID]) {
        self.dockIDs = dockIDs
        super.init(title: "Edit Dock", icon: .symbol("square.grid.2x2"), sectionTitle: "Add to Dock")
    }

    var selectedIsInDock: Bool {
        results.selectedItem.map { dockIDs().contains($0.id) } ?? false
    }

    override func show(_ rows: [RootItem], section title: String, keeping kept: ItemID?) {
        let ids = dockIDs()
        let docked = rows.filter { ids.contains($0.id) }.sorted {
            (ids.firstIndex(of: $0.id) ?? 0) < (ids.firstIndex(of: $1.id) ?? 0)
        }
        let others = rows.filter { !ids.contains($0.id) }
        let sections = [ResultSection(kind: .results, title: "In Dock", rows: docked),
                        ResultSection(kind: .results, title: title, rows: others)].filter { !$0.rows.isEmpty }
        loadViewIfNeeded()
        results.show(sections, keeping: kept)
        results.isHidden = sections.isEmpty
        emptyState.isHidden = !sections.isEmpty
    }
}

/// The editor's three edits, which ↵, ⇧⌘↑, ⇧⌘↓, and ⌘K run.
private enum DockEdit: String, CaseIterable {
    case toggle, moveUp, moveDown

    var shortcut: Shortcut {
        switch self {
        case .toggle: .primaryAction
        case .moveUp: .moveFavoriteUp
        case .moveDown: .moveFavoriteDown
        }
    }

    init?(_ shortcut: Shortcut) {
        guard let edit = Self.allCases.first(where: { $0.shortcut == shortcut }) else { return nil }
        self = edit
    }

    func title(inDock: Bool) -> String {
        switch self {
        case .toggle: inDock ? "Remove from Dock" : "Add to Dock"
        case .moveUp: "Move Up in Dock"
        case .moveDown: "Move Down in Dock"
        }
    }
}

extension PanelController {
    private var dock: DockWindow { panel.dock }
    private var dockEditor: DockEditorScreen? { navigation.top?.content as? DockEditorScreen }

    private var dockIDs: [ItemID] {
        DockList.resolved(settings.value(.dockItems), known: Set(items.map(\.id)))
    }

    private var dockItems: [RootItem] {
        dockIDs.compactMap { id in items.first { $0.id == id } }
    }

    /// Redraws a shown dock after an edit, or after an app rescan found an app it lists.
    func refreshDock() {
        if dock.isVisible { dock.show(dockItems) }
    }

    func makeDock() {
        dock.onRun = { [unowned self] item in
            if navigation.top != nil { popToRoot() }
            _ = run(ShortcutTable.keys(for: .primaryAction), on: item)
        }
        dock.onEdit = { [unowned self] in
            guard dockEditor == nil else { return }
            if navigation.top != nil { popToRoot() }
            let editor = DockEditorScreen { [unowned self] in dockIDs }
            editor.results.onSelectionChange = { [unowned self] in selectionChanged() }
            push(editor, command: DockEditorScreen.command)
            // Rows set before the push are laid out in a zero-height list, which scrolls the first header away.
            editor.setItems(items)
        }
    }

    /// Under the launcher in the Default window mode, when the screen has room for it. It orders in a turn after the
    /// launcher, so it never delays the search field.
    func showDock() {
        DispatchQueue.main.async { [self] in
            let frame = NSRect(
                x: panel.frame.minX, y: panel.frame.minY - DockWindow.height, width: panel.frame.width,
                height: DockWindow.height
            )
            guard panel.isVisible, settings.value(.windowMode) == .default, let visible = panel.screen?.visibleFrame,
                  frame.minY >= visible.minY
            else { return hideDock() }
            dock.show(dockItems)
            dock.setFrame(frame, display: false)
            panel.addChildWindow(dock, ordered: .below)
        }
    }

    func hideDock() {
        dock.clearHover()
        panel.removeChildWindow(dock)
        dock.orderOut(nil)
    }

    /// The footer's primary title on the editor; nil elsewhere.
    var dockEditorPrimaryTitle: String? {
        dockEditor.map { DockEdit.toggle.title(inDock: $0.selectedIsInDock) }
    }

    /// ⌘K on the editor lists its edits; nil elsewhere or with no row selected.
    var dockEdits: [ActionSection]? {
        guard let editor = dockEditor, let item = editor.results.selectedItem else { return nil }
        let edits: [DockEdit] = editor.selectedIsInDock ? DockEdit.allCases : [.toggle]
        return [ActionSection(title: item.title, actions: edits.map { edit in
            Action(
                id: edit.rawValue, title: edit.title(inDock: editor.selectedIsInDock),
                shortcut: ShortcutTable.keys(for: edit.shortcut)
            )
        })]
    }

    func handleOnDockEditor(_ shortcut: Shortcut) -> Bool {
        guard let edit = DockEdit(shortcut) else { return false }
        return runDockEdit(edit)
    }

    func runOnDock(_ action: Action) -> Bool {
        guard let edit = DockEdit(rawValue: action.id) else { return false }
        return runDockEdit(edit)
    }

    func runOnDock(_ keys: KeyCombo) -> Bool {
        guard let shortcut = ShortcutTable.shortcut(for: keys) else { return false }
        return handleOnDockEditor(shortcut)
    }

    /// Saves at once and redraws the editor and the dock. A full dock shakes the launcher instead.
    private func runDockEdit(_ edit: DockEdit) -> Bool {
        guard let editor = dockEditor, let item = editor.results.selectedItem else { return false }
        closeActionPanel()
        let ids = dockIDs
        let edited = switch edit {
        case .toggle: DockList.toggling(item.id, in: ids)
        case .moveUp: DockList.moving(item.id, by: -1, in: ids)
        case .moveDown: DockList.moving(item.id, by: 1, in: ids)
        }
        guard let edited else {
            panel.shake()
            return true
        }
        do {
            let saved = DockList.saving(edited, over: settings.value(.dockItems), known: Set(items.map(\.id)))
            try settings.set(saved, for: .dockItems)
        } catch {
            log.error("dock.save failed: \(error.localizedDescription, privacy: .public)")
            panel.shake()
            return true
        }
        editor.filter(header.field.stringValue, keeping: item.id)
        updateFooter()
        refreshDock()
        return true
    }
}
