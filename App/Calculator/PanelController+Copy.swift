import AppKit
import HelmCore

extension PanelController {
    func copy(_ text: String, hud message: String) {
        let screen = panel.screen?.frame
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        send(.commandRan(closesWindow: true, at: Date()))
        if let screen { hud.show(message, on: screen) }
    }

    /// An error row has no answer, so Copy Answer shakes the panel and leaves the clipboard alone.
    func copyCalculation(_ action: ItemAction, result: CalcResult, expression: String) {
        guard action == .copyAnswer else { return copy(expression, hud: "Copied to Clipboard") }
        guard let answer = result.copyableAnswer else { return shake() }
        copy(answer, hud: "Copied to Clipboard")
    }
}
