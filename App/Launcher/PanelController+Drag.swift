import AppKit
import HelmCore

enum PanelPositionCommand {
    static let reset = CommandID("helm.reset-panel-position")
    static let table = [
        Command(
            id: reset, title: "Reset Panel Position", subtitle: "Helm",
            icon: .tile(symbol: "arrow.counterclockwise", group: .helm)
        )
    ]
}

extension NSScreen {
    /// The first screen under `point` by `PanelFrame.screen(under:in:)`.
    static func under(_ point: CGPoint) -> NSScreen? {
        let frame = PanelFrame.screen(under: point, in: screens.map(\.frame))
        return screens.first { $0.frame == frame }
    }

    /// Stays the same for a display across reboots and arrangement changes, unlike its display ID.
    var displayUUID: String? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

extension PanelController {
    func openingFrame(on screen: NSScreen) -> CGRect {
        let saved = screen.displayUUID.flatMap { settings.value(.panelPositions)[$0] }
        return PanelFrame.frame(for: screen.frame, visible: screen.visibleFrame, saved: saved)
    }

    /// Follows the pointer until the button comes up, with the screen's center lines shown, then keeps the place for
    /// the screen it was dropped on.
    func dragPanel() {
        let start = NSEvent.mouseLocation
        let startOrigin = panel.frame.origin
        var droppedOn: NSScreen?
        let events: NSEvent.EventTypeMask = [.leftMouseDragged, .leftMouseUp]
        while let event = panel.nextEvent(matching: events), event.type == .leftMouseDragged {
            let mouse = NSEvent.mouseLocation
            guard let screen = NSScreen.under(mouse) else { continue }
            let proposed = CGRect(
                origin: CGPoint(x: startOrigin.x + mouse.x - start.x, y: startOrigin.y + mouse.y - start.y),
                size: panel.frame.size
            )
            let drag = PanelFrame.dragged(proposed, screen: screen.frame, visible: screen.visibleFrame)
            panel.setFrameOrigin(drag.frame.origin)
            guides.show(drag, on: screen.frame)
            droppedOn = screen
        }
        guides.orderOut(nil)
        guard let screen = droppedOn else { return }
        guard let id = screen.displayUUID else { return log.error("panel.dragged failed: screen has no UUID") }
        var positions = settings.value(.panelPositions)
        positions[id] = PanelFrame.offset(of: panel.frame, on: screen.frame)
        do {
            try settings.set(positions, for: .panelPositions)
        } catch {
            log.error("panel.dragged failed to save: \(String(describing: error), privacy: .public)")
        }
        log.notice("panel.dragged frame=\(NSStringFromRect(self.panel.frame), privacy: .public)")
    }

    func resetPanelPosition() {
        do {
            try settings.set([:], for: .panelPositions)
        } catch {
            log.error("panel.reset_position failed: \(String(describing: error), privacy: .public)")
            return toast.show("Failed to Reset Panel Position", style: .failure)
        }
        log.notice("panel.reset_position")
        guard panel.isVisible, let screen = panel.screen else { return }
        panel.setFrame(PanelFrame.frame(for: screen.frame), display: true, animate: true)
        toast.show("Panel Position Reset", style: .success)
    }
}

/// The screen's vertical and horizontal center lines behind the panel while it is dragged. A line the panel is
/// centered on is drawn stronger.
final class GuideLinesWindow: NSPanel {
    private let vertical = NSView()
    private let horizontal = NSView()

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .floating
        collectionBehavior = [.transient, .ignoresCycle, .canJoinAllApplications]
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        animationBehavior = .none
        for line in [vertical, horizontal] {
            line.wantsLayer = true
            contentView?.addSubview(line)
        }
    }

    func show(_ drag: PanelFrame.Drag, on screen: CGRect) {
        if frame != screen { setFrame(screen, display: false) }
        vertical.frame = CGRect(x: (screen.width / 2).rounded(.down), y: 0, width: 1, height: screen.height)
        horizontal.frame = CGRect(x: 0, y: (screen.height / 2).rounded(.down), width: screen.width, height: 1)
        vertical.layer?.backgroundColor = Self.color(strong: drag.onVerticalCenter)
        horizontal.layer?.backgroundColor = Self.color(strong: drag.onHorizontalCenter)
        orderFront(nil)
    }

    private static func color(strong: Bool) -> CGColor {
        NSColor.controlAccentColor.withAlphaComponent(strong ? 1 : 0.35).cgColor
    }
}
