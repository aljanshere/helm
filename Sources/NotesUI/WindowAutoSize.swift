import AppKit

/// windowAutoSize.ts: the notes window follows its content's height between 128 and 860 (× zoom), and a manual
/// height change turns auto-size off.
@MainActor
public enum WindowAutoSize {
    static let enabledKey = "notes-window-auto-size-enabled"

    /// Dynamic height: on until turned off, so the window grows and shrinks with its text.
    public static var isEnabled: Bool {
        get { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// The find bar's height at zoom 1 while shown; `NotesView` sets it.
    static var findBarHeight: CGFloat = 0

    /// The smallest auto-size height at zoom 1.
    public nonisolated static let minimumHeight: CGFloat = 128

    public nonisolated static func computeTargetHeight(
        content: CGFloat, findBar: CGFloat, chrome: CGFloat, zoom: CGFloat
    ) -> CGFloat {
        max(minimumHeight * zoom, min(content + findBar + chrome, 860 * zoom))
    }

    /// `frame` at `target`'s height with its top edge kept, but never past `visible`'s bottom: near the Dock the
    /// window stops growing and the editor scrolls, so typing never moves the window or pushes it off screen.
    /// When less than `minimum` fits under the top (the Dock grew under the window), the window keeps `minimum`
    /// and moves up onto `visible`'s bottom.
    public nonisolated static func fitted(
        _ frame: CGRect, to target: CGFloat, minimum: CGFloat, visible: CGRect
    ) -> CGRect {
        let height = min(target, max(minimum, frame.maxY - visible.minY))
        return CGRect(x: frame.minX, y: max(frame.maxY - height, visible.minY), width: frame.width, height: height)
    }

    /// A height more than 2 px off the one our last resize achieved, outside our own resize, is the user's.
    public nonisolated static func isManualResize(height: CGFloat, achieved: CGFloat, resizing: Bool) -> Bool {
        !resizing && abs(height - achieved) > 2
    }

    /// Text height (fully laid out) + find bar + the scroll view's chrome insets, clamped; nil without a text view.
    public static func targetHeight(of window: NSWindow, zoom: Double) -> CGFloat? {
        window.contentView?.layoutSubtreeIfNeeded()
        guard let content = window.contentView, let textView = notesTextView(in: content),
              let layoutManager = textView.textLayoutManager, let insets = textView.enclosingScrollView?.contentInsets
        else { return nil }
        layoutManager.ensureLayout(for: layoutManager.documentRange)
        let zoom = CGFloat(zoom)
        return computeTargetHeight(
            content: textView.textHeight, findBar: findBarHeight * zoom, chrome: insets.top + insets.bottom, zoom: zoom
        ).rounded(.up)
    }

    /// The editor or the deleted-note preview, whichever is shown.
    private static func notesTextView(in view: NSView) -> NotesTextView? {
        view as? NotesTextView ?? view.subviews.lazy.compactMap(notesTextView).first
    }
}
