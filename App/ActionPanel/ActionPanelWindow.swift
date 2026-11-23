import AppKit
import HelmCore

final class ActionPanelWindow: NSPanel {
    static let width: CGFloat = 350
    static let maximumHeight: CGFloat = 280
    static let cornerRadius: CGFloat = 18
    static let inset: CGFloat = 8
    static let chatWidth: CGFloat = 500
    static let chatMaximumHeight: CGFloat = 375
    static let chatCornerRadius: CGFloat = 18
    /// How far the AI Chat list's top edge sits below the window's.
    static let chatTop: CGFloat = 90

    var onKeys: (KeyCombo) -> Bool = { _ in false }
    /// False from the start of a fade-out, so a reopen while it fades brings the panel back.
    private(set) var isOpen = false

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Self.maximumHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .modalPanel
        collectionBehavior = [.transient, .ignoresCycle, .canJoinAllApplications]
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        canHide = false
        title = "Actions"
    }

    /// The caret is the text color, not the system accent color.
    override func fieldEditor(_ createFlag: Bool, for object: Any?) -> NSText? {
        let editor = super.fieldEditor(createFlag, for: object)
        (editor as? NSTextView)?.insertionPointColor = Tokens.textPrimary
        return editor
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let composing = (firstResponder as? NSTextView)?.hasMarkedText() == true
        guard !composing, onKeys(KeyCombo(event: event)) else { return super.performKeyEquivalent(with: event) }
        return true
    }

    /// Fades in over 70 ms or out over 120 ms, at once under Reduce Motion. A fade-out orders the panel out unless a
    /// fade-in started meanwhile.
    func fade(in shows: Bool) {
        isOpen = shows
        // A fading-out list takes no clicks.
        ignoresMouseEvents = !shows
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            alphaValue = 1
            if !shows { orderOut(nil) }
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = shows ? 0.07 : 0.12
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = shows ? 1 : 0
        } completionHandler: { [weak self] in
            // AppKit runs the completion on the main thread.
            MainActor.assumeIsolated {
                guard let self, !self.isOpen else { return }
                self.orderOut(nil)
            }
        }
    }

    static func frame(in launcher: NSRect, height: CGFloat) -> NSRect {
        let height = min(height, maximumHeight)
        return NSRect(x: launcher.maxX - inset - width, y: launcher.minY + inset, width: width, height: height)
    }
}
