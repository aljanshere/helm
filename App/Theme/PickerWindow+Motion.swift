import AppKit

/// The dropdown's open and close. The target's Settings dropdown shows and hides in one frame, and a native menu opens
/// in one frame and fades out over about 150 ms [V helm-vm2, 60 fps screen recordings]. The close is the native
/// menu's fade; the open adds a short fade and grow so the dropdown does not pop in.
extension PickerWindow {
    private static let openDuration: TimeInterval = 0.15
    private static let closeDuration: TimeInterval = 0.15
    private static let openScale: CGFloat = 0.96

    /// Fades in and grows from `openScale` toward the trigger above it; with Reduce Motion it only fades.
    func animateOpen() {
        alphaValue = 0
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.openDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            animator().alphaValue = 1
        }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let layer = contentView?.layer else { return }
        let bounds = layer.bounds
        var grow = CATransform3DMakeTranslation(bounds.width / 2, bounds.height, 0)
        grow = CATransform3DScale(grow, Self.openScale, Self.openScale, 1)
        grow = CATransform3DTranslate(grow, -bounds.width / 2, -bounds.height, 0)
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = grow
        animation.toValue = CATransform3DIdentity
        animation.duration = Self.openDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(animation, forKey: "open")
    }

    /// Fades out, then runs `done`, which orders the window out unless it opened again meanwhile.
    func fadeOut(then done: @escaping @MainActor () -> Void) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.closeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated(done)
        }
    }
}
