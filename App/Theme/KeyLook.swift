import AppKit

extension NSWindow {
    /// True while the window is key or shows a child window that takes the keyboard for it: a picker, ⌘K, or an alert.
    /// A window returns this from AppKit's private `hasKeyAppearance`, the getter behind the frame edge, the shadow,
    /// and glass, so it does not draw as a window that lost focus under its own child.
    var keepsKeyLook: Bool {
        isKeyWindow || childWindows?.contains(where: \.canBecomeKey) == true
    }

    /// AppKit turns the text caret on and off when the key look changes, and `keepsKeyLook` holds the look through a
    /// child's key turn. So a window that keeps its look calls this when it becomes or resigns key, and its caret stops
    /// blinking beside the child's.
    func updateCaret() {
        (firstResponder as? NSTextView)?.updateInsertionPointStateAndRestartTimer(true)
    }
}
