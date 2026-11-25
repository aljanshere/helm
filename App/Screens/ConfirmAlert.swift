import AppKit
import HelmCore
import NotesUI

final class ConfirmAlert: NSPanel, GlassWindow {
    private static let width: CGFloat = 280

    private(set) var glassContent = NSView()
    let glassCornerRadius: CGFloat = 18
    var onConfirm: () -> Void = {}
    var onCancel: () -> Void = {}
    private let titleLabel = NSTextField(labelWithString: "")
    private let messageLabel = NSTextField(wrappingLabelWithString: "")
    private let confirmButton = NSButton(title: "", target: nil, action: nil)
    private var keyGate = AlertKeyGate(shownAt: 0)

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 160),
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
        title = "Confirm"
        glassContent = makeContent()
        showGlass()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        guard admits(event) else { return }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard admits(event) else { return true }
        return super.performKeyEquivalent(with: event)
    }

    private func admits(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return true }
        return keyGate.admits(pressedAt: event.timestamp, isRepeat: event.isARepeat)
    }

    private func makeContent() -> NSView {
        let surface = NSView()
        surface.setAccessibilityElement(true)
        surface.setAccessibilityRole(.group)
        surface.setAccessibilityIdentifier("helm.alert")
        titleLabel.alignment = .center
        titleLabel.setAccessibilityIdentifier("helm.alert.title")
        messageLabel.alignment = .center
        messageLabel.preferredMaxLayoutWidth = Self.width - 32
        let cancelButton = NSButton(title: "Cancel", target: self, action: #selector(cancelPressed))
        cancelButton.keyEquivalent = "\u{1b}"
        cancelButton.setAccessibilityIdentifier("helm.alert.cancel")
        confirmButton.target = self
        confirmButton.action = #selector(confirmPressed)
        confirmButton.keyEquivalent = "\r"
        confirmButton.hasDestructiveAction = true
        confirmButton.bezelColor = Tokens.red
        confirmButton.setAccessibilityIdentifier("helm.alert.confirm")
        for button in [cancelButton, confirmButton] { button.controlSize = .large }
        let buttons = NSStackView(views: [cancelButton, confirmButton])
        buttons.distribution = .fillEqually
        let stack = NSStackView(views: [titleLabel, messageLabel, buttons])
        stack.orientation = .vertical
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 16, bottom: 16, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false
        surface.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: surface.topAnchor),
            stack.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            buttons.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32),
            messageLabel.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32)
        ])
        return surface
    }

    /// Shows the alert over the center of `parent`; it takes key, so ↵ and Esc pressed 250 ms or more after it shows
    /// reach its buttons.
    func show(title: String, message: String, confirmTitle: String, over parent: NSWindow) {
        titleLabel.attributedStringValue = NSAttributedString(string: title, attributes: [
            .font: Tokens.inter(size: 13, weight: 600), .foregroundColor: Tokens.textPrimary
        ])
        // The shared text styles truncate a single line; the message wraps.
        messageLabel.attributedStringValue = NSAttributedString(string: message, attributes: [
            .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textSecondary
        ])
        confirmButton.attributedTitle = NSAttributedString(string: confirmTitle, attributes: [
            .font: Tokens.inter(size: 13, weight: 500), .foregroundColor: NSColor.white
        ])
        let size = contentView?.fittingSize ?? frame.size
        let origin = NSPoint(x: parent.frame.midX - Self.width / 2, y: parent.frame.midY - size.height / 2)
        setFrame(NSRect(origin: origin, size: NSSize(width: Self.width, height: size.height)), display: false)
        keyGate = .confirm(shownAt: ProcessInfo.processInfo.systemUptime)
        ignoresMouseEvents = false
        Motion.fadeIn(self) {
            parent.addChildWindow(self, ordered: .above)
            orderFront(nil)
        }
        makeKey()
    }

    /// From `show` until `dismiss` or `fadeOut`. The window stays on screen a moment longer while it fades out.
    var isShown: Bool { parent != nil }

    /// Orders out at once, for a parent that hides or closes with it.
    func dismiss() {
        guard isVisible else { return }
        parent?.removeChildWindow(self)
        orderOut(nil)
    }

    /// Lets go of its parent at once, so the parent's keys and clicks act as closed, and fades out.
    func fadeOut() {
        guard isShown else { return }
        parent?.removeChildWindow(self)
        ignoresMouseEvents = true
        Motion.fadeOut(self)
    }

    @objc private func confirmPressed() {
        onConfirm()
    }

    @objc private func cancelPressed() {
        onCancel()
    }
}
