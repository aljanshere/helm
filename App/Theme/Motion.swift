import AppKit
import HelmCore

/// Every Helm timing in one place, fitted to 60 fps recordings of the reference. The launcher itself opens, closes,
/// resizes, and swaps screens in one frame, so nothing here runs before the panel's first frame or holds back a key.
/// Under Reduce Motion every animation here ends at once.
@MainActor
enum Motion {
    /// The ⌘K panel fades in and out on the ease-out curve: in about 4 frames, out about 7.
    static let popoverIn: TimeInterval = 0.07
    static let popoverOut: TimeInterval = 0.12
    /// A dropdown fades in as it grows from `dropdownScale` toward its trigger, and fades out. The target's dropdowns
    /// show and hide in one frame, and a native menu opens in one frame and fades out over about 150 ms [V helm-vm2,
    /// 60 fps screen recordings]; the open adds the grow so a dropdown does not pop in.
    static let dropdownIn: TimeInterval = 0.15
    static let dropdownOut: TimeInterval = 0.15
    static let dropdownScale: CGFloat = 0.96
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

    /// Runs `changes` through the animator proxies over `duration`, at once under Reduce Motion. A window's alpha
    /// goes through `fade` instead.
    static func animate(
        _ duration: TimeInterval, curve: CAMediaTimingFunctionName = .easeOut, _ changes: () -> Void,
        completion: (@MainActor () -> Void)? = nil
    ) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = isReduced ? 0 : duration
            context.timingFunction = CAMediaTimingFunction(name: curve)
            changes()
        } completionHandler: {
            MainActor.assumeIsolated { completion?() }
        }
    }

    private static var fades: [ObjectIdentifier: WindowFade] = [:]

    /// Steps `window`'s alpha from where it is to `alpha` once a display frame over `duration`, then runs
    /// `completion`. A zero duration or Reduce Motion sets it at once. A later fade of the same window replaces this
    /// one, which then never completes. The animator dated a window's alpha fade from a clock 15 to over 120 ms behind
    /// the call [V helm-vm2], so a fade out often ended on its first frame; this fade counts from its own first frame.
    static func fade(
        _ window: NSWindow, to alpha: CGFloat, over duration: TimeInterval, curve: CAMediaTimingFunctionName = .easeOut,
        completion: (@MainActor () -> Void)? = nil
    ) {
        let key = ObjectIdentifier(window)
        fades.removeValue(forKey: key)?.stop()
        guard duration > 0, !isReduced else {
            window.alphaValue = alpha
            completion?()
            return
        }
        fades[key] = WindowFade(window, to: alpha, over: duration, curve: curve) {
            fades[key] = nil
            completion?()
        }
    }

    /// Orders `window` in through `orderIn` and fades it in; it takes keys from the first frame. A window still fading
    /// out fades back in from where it is. The fade starts on the next turn, once the window's first frame is drawn:
    /// started at once, the layout of that frame used up most of it and the window showed in one step. With `grows`
    /// the content also grows from `dropdownScale` toward its top edge, unless Motion is reduced.
    static func fadeIn(
        _ window: NSWindow, over duration: TimeInterval = popoverIn, curve: CAMediaTimingFunctionName = .easeOut,
        grows: Bool = false, orderIn: () -> Void
    ) {
        if !window.isVisible { window.alphaValue = 0 }
        orderIn()
        DispatchQueue.main.async {
            // A child window closed within the same turn stays closed.
            guard window.parent != nil else { return }
            fade(window, to: 1, over: duration, curve: curve)
            if grows, !isReduced, let layer = window.contentView?.layer { grow(layer, over: duration, curve: curve) }
        }
    }

    /// Scales `layer` from `dropdownScale` about its top center back to its own size. Only the presentation moves:
    /// the layer's own transform stays identity, so the end state is the window as drawn without it.
    private static func grow(_ layer: CALayer, over duration: TimeInterval, curve: CAMediaTimingFunctionName) {
        let bounds = layer.bounds
        var start = CATransform3DMakeTranslation(bounds.width / 2, bounds.height, 0)
        start = CATransform3DScale(start, dropdownScale, dropdownScale, 1)
        start = CATransform3DTranslate(start, -bounds.width / 2, -bounds.height, 0)
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = start
        animation.toValue = CATransform3DIdentity
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: curve)
        layer.add(animation, forKey: "grow")
    }

    /// Fades out a child window its parent already let go, then orders it out, unless it was opened again meanwhile.
    static func fadeOut(
        _ window: NSWindow, over duration: TimeInterval = popoverOut, curve: CAMediaTimingFunctionName = .easeOut,
        orderedOut: (@MainActor () -> Void)? = nil
    ) {
        fade(window, to: 0, over: duration, curve: curve) {
            guard window.parent == nil else { return }
            window.orderOut(nil)
            orderedOut?()
        }
    }
}

/// One `Motion.fade` in flight, stepped by the window's display link and timed from the link's first frame.
@MainActor
private final class WindowFade: NSObject {
    private let window: NSWindow
    private let from: CGFloat
    private let target: CGFloat
    private let duration: TimeInterval
    private let curve: TimingCurve
    private let completion: @MainActor () -> Void
    private var link: CADisplayLink?
    private var start: CFTimeInterval?

    init(
        _ window: NSWindow, to target: CGFloat, over duration: TimeInterval, curve: CAMediaTimingFunctionName,
        completion: @escaping @MainActor () -> Void
    ) {
        self.window = window
        from = window.alphaValue
        self.target = target
        self.duration = duration
        var first: [Float] = [0, 0], second: [Float] = [0, 0]
        let function = CAMediaTimingFunction(name: curve)
        function.getControlPoint(at: 1, values: &first)
        function.getControlPoint(at: 2, values: &second)
        self.curve = TimingCurve(
            first: CGPoint(x: CGFloat(first[0]), y: CGFloat(first[1])),
            second: CGPoint(x: CGFloat(second[0]), y: CGFloat(second[1]))
        )
        self.completion = completion
        super.init()
        link = window.displayLink(target: self, selector: #selector(step))
        link?.add(to: .main, forMode: .common)
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    /// Each frame shows the fade as it stands when that frame reaches the screen; the first shows one frame of it.
    @objc private func step(_ link: CADisplayLink) {
        let start = start ?? link.targetTimestamp - link.duration
        self.start = start
        let time = (link.targetTimestamp - start) / duration
        window.alphaValue = from + (target - from) * CGFloat(curve.progress(at: time))
        guard time >= 1 else { return }
        stop()
        completion()
    }
}
