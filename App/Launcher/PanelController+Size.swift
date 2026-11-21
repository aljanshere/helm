import AppKit
import HelmCore

extension PanelController {
    private var panelSize: PanelSize {
        PanelSize(
            mode: settings.value(.windowMode), query: header.field.stringValue, isPushed: navigation.top != nil,
            listRevealed: listRevealed
        )
    }

    /// The opening frame at `PanelSize`'s height, with the full panel's top-left corner.
    func sizedOpeningFrame(on screen: NSScreen) -> CGRect {
        listRevealed = false
        let size = panelSize
        apply(size)
        return PanelFrame.resized(openingFrame(on: screen), to: size, visible: screen.visibleFrame)
    }

    /// Grows or shrinks the shown panel to `PanelSize`, keeping its top-left corner. A query ends a revealed list,
    /// so clearing it shrinks the panel again.
    func updatePanelSize() {
        if !header.field.stringValue.isEmpty { listRevealed = false }
        let size = panelSize
        apply(size)
        guard panel.isVisible, panel.frame.height != size.height, let visible = panel.screen?.visibleFrame else {
            return
        }
        panel.setFrame(PanelFrame.resized(panel.frame, to: size, visible: visible), display: true)
        // The selected row's argument fields show only in the full panel.
        selectionChanged()
    }

    var isCompact: Bool { panelSize == .compact }

    /// The compact panel shows no rows: ↑ or ↓ reveals the list with its first row selected, and ⌘K and ⇧⌘K do nothing.
    func handleInCompactPanel(_ shortcut: Shortcut) -> Bool {
        guard panelSize == .compact else { return false }
        switch shortcut {
        case .previousRow, .nextRow:
            listRevealed = true
            updatePanelSize()
        case .toggleActionPanel, .toggleAboutMenu: break
        default: return false
        }
        return true
    }

    /// Running an item whose argument fields the compact panel hides grows the panel, selects the item, and moves
    /// the caret into its first argument field. Returns false when the panel is not compact.
    func revealArguments(of item: ItemID) -> Bool {
        guard isCompact, results.select(item) else { return false }
        listRevealed = true
        updatePanelSize()
        _ = header.moveFocus(by: 1)
        return true
    }

    /// The compact panel shows no rows, so ↵ and a reveal start from the top row and no argument fields show.
    private func apply(_ size: PanelSize) {
        showFavorites(in: size)
        guard size == .compact else { return }
        results.selectTopRow()
        selectionChanged()
    }

    private func showFavorites(in size: PanelSize) {
        header.showsFavorites = size == .compact && settings.value(.showFavoritesInCompactMode)
            && !header.favorites.isEmpty
    }
}
