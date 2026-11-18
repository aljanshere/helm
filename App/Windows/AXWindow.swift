import AppKit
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

    /// Enhanced user interface makes some apps animate the change and land on the wrong frame, so it is off while
    /// the frame is set. Size goes first and again last, because a window moving to a smaller screen is clamped to
    /// the screen it is on.
    func setFrame(_ frame: CGRect) {
        let target = Self.flipped(frame)
        var enhanced: CFTypeRef?
        let wasEnhanced = AXUIElementCopyAttributeValue(app, Self.enhancedUserInterface, &enhanced) == .success
            && (enhanced as? Bool) == true
        if wasEnhanced { set(Self.enhancedUserInterface, kCFBooleanFalse, on: app) }
        var size = target.size
        var origin = target.origin
        if let size = AXValueCreate(.cgSize, &size), let origin = AXValueCreate(.cgPoint, &origin) {
            set(kAXSizeAttribute as CFString, size, on: element)
            set(kAXPositionAttribute as CFString, origin, on: element)
            set(kAXSizeAttribute as CFString, size, on: element)
        }
        if wasEnhanced { set(Self.enhancedUserInterface, kCFBooleanTrue, on: app) }
    }

    private func value(of attribute: String) -> AXValue? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success, let value,
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXValue.self)
    }

    private func set(_ attribute: CFString, _ value: CFTypeRef, on element: AXUIElement) {
        let error = AXUIElementSetAttributeValue(element, attribute, value)
        guard error != .success else { return }
        Self.log.error("ax.set \(attribute as String, privacy: .public) failed: \(error.rawValue)")
    }

    /// Both systems share the primary screen's left edge and mirror y around its height.
    private static func flipped(_ rect: CGRect) -> CGRect {
        let height = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }
}
