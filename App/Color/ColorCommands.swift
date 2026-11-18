import AppKit
import HelmCore

enum ColorCommands {
    static let pick = CommandID("helm.pick-color")

    static let table = [
        Command(id: pick, title: "Pick Color", subtitle: "Color Picker", icon: .symbol("eyedropper"))
    ]
}

extension PanelController {
    /// The panel hides before the loupe shows, so the loupe never samples Helm. Esc in the loupe changes nothing.
    func pickColor() {
        send(.commandRan(closesWindow: true, at: Date()))
        NSColorSampler().show { [weak self] picked in
            MainActor.assumeIsolated { self?.sampled(picked) }
        }
        log.notice("color.sampler shown")
    }

    private func sampled(_ picked: NSColor?) {
        guard let srgb = picked?.usingColorSpace(.sRGB) else {
            log.notice("color.sampler cancelled")
            return
        }
        let color = ColorValue(unitRed: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent)
        copyColor(color, on: PanelFrame.screen(under: NSEvent.mouseLocation, in: NSScreen.screens.map(\.frame)))
    }

    func copyColor(_ color: ColorValue, on screen: CGRect?) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(color.hex, forType: .string)
        send(.commandRan(closesWindow: true, at: Date()))
        if let screen { hud.show("Copied Color \(color.hex)", on: screen) }
        log.notice("color.copied hex=\(color.hex, privacy: .public)")
    }
}
