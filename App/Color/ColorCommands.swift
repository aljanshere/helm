import AppKit
import ErrorReports
import HelmCore
import os

enum ColorCommands {
    static let pick = CommandID("helm.pick-color")
    /// Set from the loupe's show until its pick or Esc, or until a hotkey finds the loupe gone.
    @MainActor static var loupe: LoupeGate?
    private static let log = Logger(subsystem: "com.aljan.helm", category: "panel")

    static let table = [
        Command(
            id: pick, title: "Pick Color", subtitle: "Color Picker",
            icon: .tile(symbol: "eyedropper.full", group: .color)
        )
    ]

    /// Checked on each hotkey press, so the window list is read only while a pick is pending.
    @MainActor static func loupeHoldsHotkeys() -> Bool {
        guard let gate = loupe else { return false }
        let now = ProcessInfo.processInfo.systemUptime
        if gate.holdsHotkeys(pressedAt: now, loupeOnScreen: loupeOnScreen()) { return true }
        loupe = nil
        log.notice("color.sampler gone")
        return false
    }

    private static func loupeOnScreen() -> Bool {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { $0[kCGWindowOwnerName as String] as? String == "ColorSampler" }
    }
}

extension PanelController {
    /// The panel hides before the loupe shows, and Helm's hotkeys do nothing until the loupe ends, so the loupe never
    /// samples a Helm window. Esc in the loupe changes nothing.
    func pickColor() {
        send(.commandRan(closesWindow: true, at: Date()))
        ColorCommands.loupe = LoupeGate(shownAt: ProcessInfo.processInfo.systemUptime)
        NSColorSampler().show { [weak self] picked in
            MainActor.assumeIsolated { self?.sampled(picked) }
        }
        log.notice("color.sampler shown")
    }

    private func sampled(_ picked: NSColor?) {
        ColorCommands.loupe = nil
        guard let srgb = picked?.usingColorSpace(.sRGB) else {
            log.notice("color.sampler cancelled")
            return
        }
        guard let color = ColorValue(
            unitRed: srgb.redComponent, green: srgb.greenComponent, blue: srgb.blueComponent
        ) else {
            log.reportError("color.sampler unreadable color=\(srgb.description, privacy: .public)")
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
