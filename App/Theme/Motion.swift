import AppKit

/// Every Helm timing in one place, fitted to 60 fps recordings of the reference. The launcher itself opens, closes,
/// resizes, and swaps screens in one frame, so nothing here runs before the panel's first frame or holds back a key.
/// Under Reduce Motion every animation here ends at once.
@MainActor
enum Motion {
    /// The ⌘K panel fades in and out on the ease-out curve: in about 4 frames, out about 7.
    static let popoverIn: TimeInterval = 0.07
    static let popoverOut: TimeInterval = 0.12
    /// A list row's hover fill shows in one frame and fades out over this.
    static let hoverOut: TimeInterval = 0.07
    /// A footer tooltip waits this long under a resting pointer, then fades in over `tooltipFade`.
    static let tooltipDelay: TimeInterval = 0.266
    static let tooltipFade: TimeInterval = 0.15
    /// A toast slides down `toastRise` points as it fades in, stays `toastStay` in all, and fades out.
    static let toastIn: TimeInterval = 0.3
    static let toastRise: CGFloat = 5
    static let toastStay: TimeInterval = 3
    static let toastOut: TimeInterval = 0.2
    /// The HUD shows in one frame, stays `hudStay`, then fades out over `hudOut`.
    static let hudStay: TimeInterval = 1.2
    static let hudOut: TimeInterval = 1.0
    /// The ⌘1 to ⌘9 numbers fade and scale in and out.
    static let numberHint: TimeInterval = 0.12

    static var isReduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Runs `changes` through the animator proxies over `duration`, at once under Reduce Motion. A nil `curve` keeps
    /// AppKit's own pacing.
    static func animate(
        _ duration: TimeInterval, curve: CAMediaTimingFunctionName? = .easeOut, _ changes: () -> Void,
        completion: (@MainActor () -> Void)? = nil
    ) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = isReduced ? 0 : duration
            context.timingFunction = curve.map(CAMediaTimingFunction.init(name:))
            changes()
        } completionHandler: {
            MainActor.assumeIsolated { completion?() }
        }
    }

    /// Orders `window` in through `orderIn` and fades it in; it takes keys from the first frame. A window still fading
    /// out fades back in from where it is. The fade starts on the next turn, once the window's first frame is drawn:
    /// started at once, the layout of that frame used up most of it and the window showed in one step.
    static func fadeIn(
        _ window: NSWindow, over duration: TimeInterval = popoverIn, curve: CAMediaTimingFunctionName = .easeOut,
        orderIn: () -> Void
    ) {
        if !window.isVisible { window.alphaValue = 0 }
        orderIn()
        DispatchQueue.main.async {
            // A child window closed within the same turn stays closed.
            guard window.parent != nil else { return }
            animate(duration, curve: curve) { window.animator().alphaValue = 1 }
        }
    }

    /// Fades out a child window its parent already let go, then orders it out, unless it was opened again meanwhile.
    static func fadeOut(
        _ window: NSWindow, over duration: TimeInterval = popoverOut, orderedOut: (@MainActor () -> Void)? = nil
    ) {
        animate(duration, { window.animator().alphaValue = 0 }, completion: {
            guard window.parent == nil else { return }
            window.orderOut(nil)
            orderedOut?()
        })
    }
}
