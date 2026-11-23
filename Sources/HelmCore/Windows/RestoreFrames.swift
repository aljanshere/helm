import CoreGraphics

/// Each window's frame before Helm first moved it, for Restore.
public struct RestoreFrames<Window: Hashable> {
    private var frames: [Window: CGRect] = [:]

    public init() {}

    /// The frame `command` gives `window`: the remembered frame for `.restore`, else the command's own frame.
    public func target(
        of command: WindowCommand, window: Window, current: CGRect, screens: [CGRect],
        settings: WindowSettings = WindowSettings()
    ) -> CGRect? {
        command == .restore ? frames[window] : command.frame(window: current, screens: screens, settings: settings)
    }

    /// Records a move that landed. Restore forgets the frame, and any other command keeps the first one.
    public mutating func moved(_ window: Window, by command: WindowCommand, from current: CGRect) {
        if command == .restore {
            frames[window] = nil
        } else if frames[window] == nil {
            frames[window] = current
        }
    }

    /// Drops the frames of windows that are gone, so a new window that reuses an old handle starts fresh.
    public mutating func forget(where isGone: (Window) -> Bool) {
        frames = frames.filter { !isGone($0.key) }
    }

    /// Like `forget(where:)`, but asks `isGone` only about the windows of one app, because asking can wait on a
    /// hung app.
    public mutating func forget(windowsOf isInApp: (Window) -> Bool, where isGone: (Window) -> Bool) {
        forget { isInApp($0) && isGone($0) }
    }
}
