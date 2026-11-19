import AppKit
import HelmCore

enum ColorCommands {
    static let pick = CommandID("helm.pick-color")
    /// Set while the Pick Color loupe shows.
    @MainActor static var isSampling = false

    static let table = [
        Command(id: pick, title: "Pick Color", subtitle: "Color Picker", icon: .symbol("eyedropper"))
    ]
}

extension PanelController {
    /// The panel hides before the loupe shows, and Helm's hotkeys do nothing until the loupe ends, so the loupe never
    /// samples a Helm window. Esc in the loupe changes nothing.
    func pickColor() {
        send(.commandRan(closesWindow: true, at: Date()))
        ColorCommands.isSampling = true
        NSColorSampler().show { [weak self] picked in
            MainActor.assumeIsolated { self?.sampled(picked) }
        }
        log.notice("color.sampler shown")
    }

    private func sampled(_ picked: NSColor?) {
        ColorCommands.isSampling = false
        guard let srgb = picked?.usingColorSpace(.sRGB) else {
            log.notice("color.sampler cancelled")
            return
        }
        guard let color = ColorValue(
            unitRed: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent
        ) else {
            log.error("color.sampler unreadable color=\(srgb.description, privacy: .public)")
            return
        }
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
