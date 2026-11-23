import AppKit

extension NSWindow {
    /// True while the window is key or shows a child window that takes the keyboard for it: a picker, ⌘K, or an alert.
    /// A window returns this from AppKit's private `hasKeyAppearance`, the getter behind the frame edge, the shadow,
    /// and glass, so it does not draw as a window that lost focus under its own child.
    var keepsKeyLook: Bool {
        isKeyWindow || childWindows?.contains(where: \.canBecomeKey) == true
    }
}
