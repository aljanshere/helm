import AppKit
import Carbon.HIToolbox
import HelmCore

final class LauncherPanel: NSPanel {
    var onClose: () -> Void = {}
    private(set) var markedRangeAtKeyDown: NSRange?

    init() {
        super.init(
            contentRect: NSRect(origin: .zero, size: PanelFrame.size),
            styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .modalPanel
        collectionBehavior = [.transient, .ignoresCycle, .canJoinAllApplications]
        tabbingMode = .disallowed
        isMovable = false
        isMovableByWindowBackground = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(button)?.isHidden = true
        }
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        canHide = false
        alphaValue = 0
        ignoresMouseEvents = true
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let editor = firstResponder as? NSTextView
            markedRangeAtKeyDown = editor?.hasMarkedText() == true ? editor?.markedRange() : nil
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let composing = (firstResponder as? NSTextView)?.hasMarkedText() == true
        let isCommandW = Int(event.keyCode) == kVK_ANSI_W
            && event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command
        guard isCommandW, !composing else { return super.performKeyEquivalent(with: event) }
        onClose()
        return true
    }
}
