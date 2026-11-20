import AppKit
import HelmCore
import NotesUI
import SwiftUI

enum OnboardingCommand {
    static let show = CommandID("helm.show-onboarding")
    static let table = [
        Command(
            id: show, title: "Show Onboarding", subtitle: "Helm", icon: .tile(symbol: "hand.wave.fill", group: .helm)
        )
    ]
}

/// The setup window: a titled window with the launcher's surface. Get Started finishes it; Skip, the close button,
/// and ⌘W skip it. Quitting Helm also closes it, with `skipped` nil, so the next launch shows it again.
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let onClose: (_ skipped: Bool?) -> Void
    private var skipped: Bool?
    private var view: OnboardingView?

    init(
        hotkey: @escaping () -> KeyCombo?, notesHotkey: KeyCombo?, setHotkey: @escaping (KeyCombo?) -> String?,
        onClose: @escaping (_ skipped: Bool?) -> Void
    ) {
        self.onClose = onClose
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: OnboardingView.size),
            styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false
        )
        // The hidden title names the window in the window list, where helmctl finds it.
        window.title = "Welcome to Helm"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.isOpaque = false
        // A step swaps its controls, and without a new key view loop Tab from the window then reaches nothing.
        window.autorecalculatesKeyViewLoop = true
        super.init(window: window)
        view = OnboardingView(hotkey: hotkey, notesHotkey: notesHotkey, setHotkey: setHotkey) { [weak self] in
            self?.skipped = $0
            self?.window?.close()
        }
        showWelcome()
        window.center()
        window.delegate = self
    }

    /// A new hosting view starts the steps again from Welcome.
    func showWelcome() {
        guard let view else { return }
        window?.contentView = PanelSurface(cornerRadius: Tokens.windowRadius, content: NSHostingView(rootView: view))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Asked for the close button and ⌘W, never when Helm quits.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        skipped = true
        return true
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        onClose(skipped)
    }
}
