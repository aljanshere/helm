import AppKit

extension PanelController {
    func copy(_ text: String, hud message: String) {
        let screen = panel.screen?.frame
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        send(.commandRan(closesWindow: true, at: Date()))
        if let screen { hud.show(message, on: screen) }
    }
}
