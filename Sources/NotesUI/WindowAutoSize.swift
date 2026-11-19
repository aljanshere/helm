import AppKit

/// windowAutoSize.ts: the notes window follows its content's height between 128 and 860 (× zoom), and a manual
/// height change turns auto-size off.
@MainActor
public enum WindowAutoSize {
    /// ui.ts `AUTO_SIZE_KEY`; off unless turned on, so the window keeps the size the user gave it.
    public static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "notes-window-auto-size-enabled") }
        set { UserDefaults.standard.set(newValue, forKey: "notes-window-auto-size-enabled") }
    }

    /// The find bar's height at zoom 1 while shown; `NotesView` sets it.
    static var findBarHeight: CGFloat = 0

    public nonisolated static func computeTargetHeight(
        content: CGFloat, findBar: CGFloat, chrome: CGFloat, zoom: CGFloat
    ) -> CGFloat {
        max(128 * zoom, min(content + findBar + chrome, 860 * zoom))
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
        let text = layoutManager.usageBoundsForTextContainer.height + textView.textContainerInset.height * 2
        let zoom = CGFloat(zoom)
        return computeTargetHeight(
            content: text, findBar: findBarHeight * zoom, chrome: insets.top + insets.bottom, zoom: zoom
        )
    }

    /// The editor or the deleted-note preview, whichever is shown.
    private static func notesTextView(in view: NSView) -> NotesTextView? {
        view as? NotesTextView ?? view.subviews.lazy.compactMap(notesTextView).first
    }
}
