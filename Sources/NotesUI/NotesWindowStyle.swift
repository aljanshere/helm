import AppKit

/// The notes window's frame and the sizes a drag by hand allows. It is titled, because AppKit gives the resize band
/// outside the frame and the corner handles only to a titled window, but its title bar and buttons are hidden and
/// its content fills the whole frame, so only the glass shows.
@MainActor
public enum NotesWindowStyle {
    public static let mask: NSWindow.StyleMask = [
        .titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel
    ]
    /// Measured on the reference by dragging each edge by hand.
    public static let minSize = NSSize(width: 420, height: 180)
    public static let maxSize = NSSize(width: 620, height: CGFloat.greatestFiniteMagnitude)

    public static func apply(to window: NSWindow) {
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(button)?.isHidden = true
        }
        window.minSize = minSize
        window.maxSize = maxSize
    }
}
