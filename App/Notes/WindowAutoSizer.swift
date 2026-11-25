import AppKit
import NotesCore
import NotesUI

/// windowAutoSize.ts `useWindowAutoSize`: resizes the notes window to its content, keeping the top edge, until the
/// user changes its height by hand.
@MainActor
final class WindowAutoSizer {
    private weak var window: NSWindow?
    private let settings: NotesCore.Settings
    private var isResizing = false
    private var isScheduled = false
    /// The window's height after our last resize; the system may clamp it away from the requested one.
    private var achieved: CGFloat

    init(window: NSWindow, settings: NotesCore.Settings) {
        self.window = window
        self.settings = settings
        achieved = window.frame.height
    }

    /// The "Enable/Disable Window Auto-Sizing" action; enabling records the current height, then fits.
    func toggle() {
        WindowAutoSize.isEnabled.toggle()
        guard WindowAutoSize.isEnabled, let window else { return }
        achieved = window.frame.height
        scheduleFit()
    }

    /// Coalesces re-measure requests into one fit after the current update; the latest content wins.
    func scheduleFit() {
        guard WindowAutoSize.isEnabled, !isScheduled else { return }
        isScheduled = true
        Task { [weak self] in self?.fit() }
    }

    func windowDidResize() {
        guard WindowAutoSize.isEnabled, let window else { return }
        if WindowAutoSize.isManualResize(height: window.frame.height, achieved: achieved, resizing: isResizing) {
            WindowAutoSize.isEnabled = false
        }
    }

    private func fit() {
        isScheduled = false
        guard WindowAutoSize.isEnabled, let window, let visible = window.screen?.visibleFrame,
              let target = WindowAutoSize.targetHeight(of: window, zoom: settings.zoom)
        else { return }
        let frame = WindowAutoSize.fitted(
            window.frame, to: target, minimum: WindowAutoSize.minimumHeight * CGFloat(settings.zoom), visible: visible
        )
        guard abs(frame.height - window.frame.height) >= 1 || abs(frame.minY - window.frame.minY) >= 1 else { return }
        isResizing = true
        window.setFrame(frame, display: true, animate: false)
        isResizing = false
        achieved = window.frame.height
    }
}
