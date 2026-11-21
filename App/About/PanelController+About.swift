import AppKit
import HelmCore

extension PanelController {
    /// The About menu is the ⌘K panel with Helm's own rows, anchored at the bottom left over the pill that opens it.
    func openAboutMenu() {
        aboutPill.clearHover()
        openActionPanel(AboutMenu.sections())
        actionPanel.setFrameOrigin(NSPoint(x: aboutMenuX, y: actionPanel.frame.minY))
        log.notice("about_menu.shown")
    }

    /// Every other ⌘K panel sits at the right, so the left anchor tells the About menu apart.
    private var aboutMenuX: CGFloat { panel.frame.minX + ActionPanelWindow.inset }
    private var showsAboutMenu: Bool { actionPanel.isVisible && actionPanel.frame.minX == aboutMenuX }

    /// Runs an About menu row; false for any other row.
    func runAbout(_ action: Action) -> Bool {
        guard let about = AboutAction(rawValue: action.id) else { return false }
        closeActionPanel()
        switch about {
        case .settings: onOpenSettings(nil)
        case .quit: NSApp.terminate(nil)
        }
        return true
    }

    /// A row's keys run it while the About menu shows, as in any ⌘K panel.
    func runAbout(_ keys: KeyCombo) -> Bool {
        guard showsAboutMenu,
              let action = AboutMenu.sections().flatMap(\.actions).first(where: { $0.shortcut == keys })
        else { return false }
        return runAbout(action)
    }

    /// A panel that hides under the pointer gets no exit event, so the footer buttons drop their hover themselves.
    func clearFooterHover() {
        footer.clearHover()
        aboutPill.clearHover()
    }

    /// A panel that shows under a resting pointer gets no enter event, so the button under the pointer hovers at once.
    func hoverFooterUnderPointer() {
        footer.hoverIfUnderPointer()
        aboutPill.hoverIfUnderPointer()
    }
}
