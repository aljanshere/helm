import AppKit
import HelmCore

final class ActionPanelWindow: NSPanel, GlassWindow {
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
    private(set) var glassContent = NSView()
    private(set) var glassCornerRadius: CGFloat = 0
    private(set) var clearGlass = ClearGlass.panel()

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

    /// Shows `list` on the theme's glass.
    func host(_ list: ActionPanelViewController) {
        glassContent = list.view
        glassCornerRadius = list.style.cornerRadius
        clearGlass = list.style.clearGlass
        showGlass()
    }

    /// From `present` until `dismiss`. The window stays on screen a moment longer while it fades out.
    var isShown: Bool { parent != nil }

    /// Fades in over `parent` and takes the keyboard at once.
    func present(over parent: NSWindow) {
        ignoresMouseEvents = false
        Motion.fadeIn(self) {
            parent.addChildWindow(self, ordered: .above)
            makeKeyAndOrderFront(nil)
        }
    }

    /// Lets go of its parent at once, so the parent's keys and clicks act as closed, and fades out. While it fades,
    /// clicks pass through to the window below, so a double-click runs its action once. `orderedOut` runs once the
    /// fade ends off screen, never when a reopen cut it short.
    func dismiss(orderedOut: (@MainActor () -> Void)? = nil) {
        parent?.removeChildWindow(self)
        ignoresMouseEvents = true
        Motion.fadeOut(self, orderedOut: orderedOut)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let composing = (firstResponder as? NSTextView)?.hasMarkedText() == true
        guard !composing, onKeys(KeyCombo(event: event)) else { return super.performKeyEquivalent(with: event) }
        return true
    }

    static func frame(in launcher: NSRect, height: CGFloat) -> NSRect {
        let height = min(height, maximumHeight)
        return NSRect(x: launcher.maxX - inset - width, y: launcher.minY + inset, width: width, height: height)
    }
}
