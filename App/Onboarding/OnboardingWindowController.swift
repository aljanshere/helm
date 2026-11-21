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

/// The setup window: a titled, always-dark window. The last step's Open Helm, or the launcher hotkey pressed on that
/// step, finishes it; the close button and ⌘W skip it. Quitting Helm also closes it, with `skipped` nil, so the
/// next launch shows it again.
final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private let onClose: (_ skipped: Bool?) -> Void
    private var skipped: Bool?
    private var view: OnboardingView?
    private(set) var step = OnboardingStep.welcome

    /// On Try it now the launcher hotkey ends onboarding instead of opening the launcher over it.
    var finishesOnHotkey: Bool { step == .tryIt }

    init(
        hotkey: @escaping () -> KeyCombo?, setHotkey: @escaping (KeyCombo?) -> String?,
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
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = OnboardingView.background
        // A step swaps its controls, and without a new key view loop Tab from the window then reaches nothing.
        window.autorecalculatesKeyViewLoop = true
        super.init(window: window)
        view = OnboardingView(hotkey: hotkey, setHotkey: setHotkey) { [weak self] in
            self?.step = $0
        } finish: { [weak self] in
            self?.finish()
        }
        showWelcome()
        // With a full-size content view the frame, not the content rect, is the canvas.
        window.setFrame(NSRect(origin: .zero, size: OnboardingView.size), display: false)
        window.center()
        window.delegate = self
    }

    /// A new hosting view starts the steps again from Welcome.
    func showWelcome() {
        guard let view else { return }
        step = .welcome
        let host = NSHostingView(rootView: view)
        // The hosting view would grow the window by the hidden title bar's height to fit the canvas below it.
        host.sizingOptions = []
        window?.contentView = host
    }

    func finish() {
        skipped = false
        window?.close()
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
