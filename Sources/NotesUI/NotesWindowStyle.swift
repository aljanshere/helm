import AppKit

/// The notes window's frame and the sizes a drag by hand allows.
@MainActor
public enum NotesWindowStyle {
    public static let mask: NSWindow.StyleMask = [.borderless, .resizable, .nonactivatingPanel]
    public static let minSize = NSSize(width: ActionPanelView.width + 16, height: 128)
    public static let maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)

    public static func apply(to window: NSWindow) {
        window.minSize = minSize
        window.maxSize = maxSize
    }
}
