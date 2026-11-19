import AppKit
import HelmCore
import NotesUI

final class LauncherPanel: NSPanel {
    let surface = NSView()
    var onShortcut: (Shortcut) -> Bool = { _ in false }
    var onNumber: (Int) -> Bool = { _ in false }
    private(set) var markedRangeAtKeyDown: NSRange?
    private var isShaking = false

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
        contentView = PanelSurface(cornerRadius: Tokens.windowRadius, content: surface)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// System uptime of the last show, the clock of `NSEvent.timestamp`.
    private(set) var shownAt: TimeInterval = 0

    override func makeKeyAndOrderFront(_ sender: Any?) {
        shownAt = ProcessInfo.processInfo.systemUptime
        super.makeKeyAndOrderFront(sender)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let editor = firstResponder as? NSTextView
            markedRangeAtKeyDown = editor?.hasMarkedText() == true ? editor?.markedRange() : nil
        }
        // A press while ⌘K shows only closes ⌘K, which closes once it resigns key to the launcher.
        if event.type == .leftMouseDown, childWindows?.contains(where: { $0 is ActionPanelWindow }) == true {
            makeKey()
            return
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let composing = (firstResponder as? NSTextView)?.hasMarkedText() == true
        let keys = KeyCombo(event: event)
        if !composing, let number = ShortcutTable.number(for: keys), onNumber(number) { return true }
        let shortcut = ShortcutTable.shortcut(for: keys)
        guard !composing, let shortcut, onShortcut(shortcut) else { return super.performKeyEquivalent(with: event) }
        return true
    }

    /// Moves the panel ±12 points and back over 0.3 s. A shake that starts during one is ignored, because the origin
    /// it would rest at is still moving.
    func shake() {
        guard !isShaking else { return }
        isShaking = true
        let origin = frame.origin
        let animation = CAKeyframeAnimation()
        animation.values = [0, -12, 12, -8, 8, -4, 4, 0].map { NSValue(point: NSPoint(x: origin.x + $0, y: origin.y)) }
        animation.duration = 0.3
        animations = ["frameOrigin": animation]
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animation.duration
            animator().setFrameOrigin(origin)
        } completionHandler: { [weak self] in
            self?.isShaking = false
        }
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
