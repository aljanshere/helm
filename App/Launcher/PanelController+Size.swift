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
        showFavorites(in: panelSize)
        return PanelFrame.resized(openingFrame(on: screen), to: panelSize, visible: screen.visibleFrame)
    }

    /// Grows or shrinks the shown panel to `PanelSize`, keeping its top-left corner. A query ends a revealed list,
    /// so clearing it shrinks the panel again.
    func updatePanelSize() {
        if !header.field.stringValue.isEmpty { listRevealed = false }
        let size = panelSize
        showFavorites(in: size)
        guard panel.isVisible, panel.frame.height != size.height, let visible = panel.screen?.visibleFrame else {
            return
        }
        panel.setFrame(PanelFrame.resized(panel.frame, to: size, visible: visible), display: true)
    }

    /// The compact panel shows no rows: ↑ or ↓ reveals the list with its first row selected, and ⌘K does nothing.
    func handleInCompactPanel(_ shortcut: Shortcut) -> Bool {
        guard panelSize == .compact else { return false }
        switch shortcut {
        case .previousRow, .nextRow:
            listRevealed = true
            updatePanelSize()
        case .toggleActionPanel: break
        default: return false
        }
        return true
    }

    private func showFavorites(in size: PanelSize) {
        header.showsFavorites = size == .compact && settings.value(.showFavoritesInCompactMode)
            && !header.favorites.isEmpty
    }
}
