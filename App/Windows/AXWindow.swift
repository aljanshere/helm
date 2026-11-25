import AppKit
import ErrorReports
import HelmCore
import os

/// The focused window of an app, read and moved through Accessibility. Frames are Cocoa frames (origin at the bottom
/// left of the primary screen, y up); Accessibility puts the origin at the top left with y down.
@MainActor
struct AXWindow {
    private static let enhancedUserInterface = "AXEnhancedUserInterface" as CFString
    private static let log = Logger(subsystem: "com.aljan.helm", category: "windows")

    let element: AXUIElement
    private let app: AXUIElement

    init?(focusedIn pid: pid_t) {
        let app = AXUIElementCreateApplication(pid)
        // A hung app would block the main thread for the default 6 s on every Accessibility call. The system-wide
        // element sets the timeout for every element, including the windows Restore remembers.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        self.app = app
        element = unsafeDowncast(value, to: AXUIElement.self)
    }

    var frame: CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let position = value(of: kAXPositionAttribute), let extent = value(of: kAXSizeAttribute),
              AXValueGetValue(position, .cgPoint, &origin), AXValueGetValue(extent, .cgSize, &size) else { return nil }
        return Self.flipped(CGRect(origin: origin, size: size))
    }

    /// False for a window with a fixed size, such as Calculator's.
    var isResizable: Bool {
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString, &settable) == .success
            && settable.boolValue
    }

    /// Enhanced user interface makes some apps animate the change and land on the wrong frame, so it is off while
    /// the frame is set. Size goes first and again last, because a window moving to a smaller screen is clamped to
    /// the screen it is on. False when the window refused the position, as a full-screen window does; a window
    /// with a fixed size refuses only the size and still moves.
    func setFrame(_ frame: CGRect) -> Bool {
        let target = Self.flipped(frame)
        var enhanced: CFTypeRef?
        let wasEnhanced = AXUIElementCopyAttributeValue(app, Self.enhancedUserInterface, &enhanced) == .success
            && (enhanced as? Bool) == true
        if wasEnhanced { set(Self.enhancedUserInterface, kCFBooleanFalse, on: app) }
        defer { if wasEnhanced { set(Self.enhancedUserInterface, kCFBooleanTrue, on: app) } }
        var size = target.size
        var origin = target.origin
        guard let size = AXValueCreate(.cgSize, &size), let origin = AXValueCreate(.cgPoint, &origin) else {
            return false
        }
        set(kAXSizeAttribute as CFString, size, on: element)
        let moved = set(kAXPositionAttribute as CFString, origin, on: element)
        set(kAXSizeAttribute as CFString, size, on: element)
        return moved
    }

    /// A window that kept a larger size than `given` shifts so it sits where `given` sits on its screen.
    func place(given: CGRect, screens: [CGRect]) {
        guard let landed = frame, landed.size != given.size else { return }
        let fitted = WindowCommand.placed(landed, given: given, screens: screens)
        if fitted != landed { _ = setFrame(fitted) }
    }

    /// Flips the window into or out of full screen. False when the window has no full-screen attribute or refused.
    func toggleFullScreen() -> Bool {
        let attribute = "AXFullScreen" as CFString
        var current: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &current) == .success,
              let isFullScreen = current as? Bool else { return false }
        return set(attribute, isFullScreen ? kCFBooleanFalse : kCFBooleanTrue, on: element)
    }

    func minimize() -> Bool {
        set(kAXMinimizedAttribute as CFString, kCFBooleanTrue, on: element)
    }

    /// True once the window closed or its app quit.
    static func isClosed(_ element: AXUIElement) -> Bool {
        var role: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .invalidUIElement
    }

    /// Read from the element itself, without asking the app.
    static func pid(of element: AXUIElement) -> pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(element, &pid) == .success ? pid : nil
    }

    private func value(of attribute: String) -> AXValue? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success, let value,
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXValue.self)
    }

    @discardableResult
    private func set(_ attribute: CFString, _ value: CFTypeRef, on element: AXUIElement) -> Bool {
        let error = AXUIElementSetAttributeValue(element, attribute, value)
        guard error != .success else { return true }
        Self.log.reportError("ax.set \(attribute as String, privacy: .public) failed: \(error.rawValue)")
        return false
    }

    /// Both systems share the primary screen's left edge and mirror y around its height.
    private static func flipped(_ rect: CGRect) -> CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }
}
