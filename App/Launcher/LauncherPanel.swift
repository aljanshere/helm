import AppKit
import HelmCore

final class LauncherPanel: NSPanel {
    var onShortcut: (Shortcut) -> Bool = { _ in false }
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
        let shortcut = ShortcutTable.shortcut(for: KeyCombo(event: event))
        guard !composing, let shortcut, onShortcut(shortcut) else { return super.performKeyEquivalent(with: event) }
        return true
    }
}

extension KeyCombo {
    init(event: NSEvent) {
        let flags = event.modifierFlags
        let pairs: [(NSEvent.ModifierFlags, Modifiers)] = [(.control, .ctrl), (.option, .opt), (.shift, .shift),
                                                           (.command, .cmd)]
        let modifiers = pairs.filter { flags.contains($0.0) }.reduce(into: Modifiers()) { $0.insert($1.1) }
        self.init(keyCode: event.keyCode, modifiers: modifiers)
    }
}
