import AppKit
import HelmCore

extension DesktopTestBuild {
    static let isActive = Bundle.main.object(forInfoDictionaryKey: infoKey) as? String == "YES"
}

extension PanelController {
    /// The gate every item action, Quick AI, Settings, and Notes pass in the desktop test build: true, after a HUD,
    /// when `DesktopTestBuild` refuses the action.
    func refusedOnDesktop(_ action: String, on kind: ItemKind) -> Bool {
        guard DesktopTestBuild.isActive, !DesktopTestBuild.allows(action, on: kind) else { return false }
        closeActionPanel()
        log.notice("desktop_test.refused action=\(action, privacy: .public)")
        if let screen = panel.screen?.frame ?? NSScreen.main?.frame { hud.show(DesktopTestBuild.refusal, on: screen) }
        return true
    }
}
