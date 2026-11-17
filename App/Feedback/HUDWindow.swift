import AppKit

/// the target app's HUD closes 1200 ms after it shows, then fades out (its frontend's default `autoCloseAfterMs` for a HUD
/// with no actions).
final class HUDWindow: NSPanel {
    private static let duration: TimeInterval = 1.2
    private static let fade: TimeInterval = 0.2
    // shortcut: the target app's docs say only "bottom of the screen", measure the target app's HUD live and copy its gap.
    private static let bottomGap: CGFloat = 100
    private static let horizontalPadding: CGFloat = 16

    private let label = NSTextField(labelWithString: "")
    private var dismissal: DispatchWorkItem?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Tokens.pillHeight, height: Tokens.pillHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        canHide = false
        ignoresMouseEvents = true
        label.setAccessibilityIdentifier("helm.hud")
        let glass = NSGlassEffectView()
        glass.cornerRadius = Tokens.pillHeight / 2
        let content = NSView()
        label.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            label.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: Self.horizontalPadding),
            label.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -Self.horizontalPadding)
        ])
        glass.contentView = content
        contentView = glass
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(_ text: String, on screen: NSRect) {
        dismissal?.cancel()
        title = text
        label.attributedStringValue = NSAttributedString(string: text, attributes: Tokens.bodyText)
        let width = ceil(label.intrinsicContentSize.width) + Self.horizontalPadding * 2
        setFrame(NSRect(
            x: (screen.midX - width / 2).rounded(), y: screen.minY + Self.bottomGap,
            width: width, height: Tokens.pillHeight
        ), display: true)
        alphaValue = 1
        orderFrontRegardless()
        let work = DispatchWorkItem { [weak self] in self?.fadeOut() }
        dismissal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration, execute: work)
    }

    private func fadeOut() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fade
            animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.alphaValue == 0 else { return }
                self.orderOut(nil)
            }
        }
    }
}
