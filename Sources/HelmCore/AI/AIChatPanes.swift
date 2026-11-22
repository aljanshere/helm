/// A side pane of the AI Chat window.
public enum AIChatPane: Sendable {
    case sidebar
    case chatSettings
}

extension AIChatLayout {
    public func shows(_ pane: AIChatPane) -> Bool {
        pane == .sidebar ? showsSidebar : showsChatSettings
    }

    /// The layout after `pane` shows or hides. `fitsBoth` is false when the chat would be narrower than its minimum
    /// beside both panes; a pane that opens then hides the other one.
    public func showing(_ pane: AIChatPane, _ shown: Bool, fitsBoth: Bool) -> AIChatLayout {
        let other = shown && !fitsBoth ? false : shows(pane == .sidebar ? .chatSettings : .sidebar)
        return pane == .sidebar
            ? AIChatLayout(showsSidebar: shown, showsChatSettings: other)
            : AIChatLayout(showsSidebar: other, showsChatSettings: shown)
    }

    /// The next layout to animate to on the way to `target`, nil once there. Panes close before any opens: one pane
    /// closing while the other opens in the same animation widens the window by their difference.
    public func step(toward target: AIChatLayout) -> AIChatLayout? {
        guard self != target else { return nil }
        let closed = AIChatLayout(
            showsSidebar: showsSidebar && target.showsSidebar,
            showsChatSettings: showsChatSettings && target.showsChatSettings
        )
        return closed != self ? closed : target
    }
}
