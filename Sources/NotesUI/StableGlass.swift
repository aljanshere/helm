import AppKit

public final class StableGlass: NSGlassEffectView {
    // AppKit's private key-state hook: `.clear` glass shows its clear (lensing) look only once the hook runs while the
    // window is key, and the frosted look otherwise. Forwarding only the key transition latches the clear look, so it
    // stays identical whether the window is key or not.
    @objc(_windowChangedKeyState) func windowChangedKeyState() {
        guard window?.isKeyWindow == true else { return }
        let selector = #selector(windowChangedKeyState)
        typealias Hook = @convention(c) (NSGlassEffectView, Selector) -> Void
        unsafeBitCast(NSGlassEffectView.instanceMethod(for: selector), to: Hook.self)(self, selector)
    }
}

/// A popover surface's 1-point inner edge: `even` all round, or `lit`, bright along the top and bottom and faint at the
/// sides, as the target's ⌘K panel draws it [V helm-vm2].
public enum PanelEdge: Sendable {
    case even, lit
}

/// The rounded behind-window surface under Helm's panels, with `content` filling it: the `.popover` material under a
/// tint that darkens it in dark mode and lightens it in light mode (see docs/spec.md, Material). A `popover` surface
/// floats over another Helm window: a lighter tint and a 1-point edge. `lightTint` replaces the light-mode tint.
/// Every surface carries a rounded mask the window's shadow follows.
public final class PanelSurface: NSVisualEffectView {
    public init(
        cornerRadius: CGFloat, content: NSView, popover: Bool = false, lightTint: NSColor? = nil,
        edge: PanelEdge = .even
    ) {
        super.init(frame: .zero)
        material = .popover
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        // The layer's rounding does not reach the window server, which shapes a borderless window's shadow from this.
        maskImage = Self.mask(cornerRadius: cornerRadius)
        let tint = PanelTint(cornerRadius: cornerRadius, popover: popover, lightTint: lightTint, edge: edge)
        for view in [tint, content] {
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    private static func mask(cornerRadius: CGFloat) -> NSImage {
        let edge = cornerRadius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: cornerRadius, left: cornerRadius, bottom: cornerRadius, right: cornerRadius)
        image.resizingMode = .stretch
        return image
    }
}

private final class PanelTint: NSView {
    /// How far the lit edge fades from its top and bottom brightness to the sides' [V helm-vm2].
    private static let litFade: CGFloat = 18
    private let popover: Bool
    private let lightTint: NSColor?
    /// The lit edge: a vertical gradient seen through a 1-point rounded border.
    private let rim: CAGradientLayer?

    init(cornerRadius: CGFloat, popover: Bool, lightTint: NSColor?, edge: PanelEdge) {
        self.popover = popover
        self.lightTint = lightTint
        rim = popover && edge == .lit ? CAGradientLayer() : nil
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = popover && rim == nil ? 1 : 0
        guard let rim else { return }
        let border = CALayer()
        border.borderWidth = 1
        border.borderColor = NSColor.black.cgColor
        border.cornerRadius = cornerRadius
        border.cornerCurve = .continuous
        rim.mask = border
        layer?.addSublayer(rim)
    }

    override func layout() {
        super.layout()
        guard let rim else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rim.frame = bounds
        rim.mask?.frame = bounds
        let fade = NSNumber(value: Double(min(Self.litFade / max(bounds.height, 1), 0.5)))
        rim.locations = [0, fade, NSNumber(value: 1 - fade.doubleValue), 1]
        CATransaction.commit()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let tint = switch (isDark, popover, lightTint) {
        case (true, false, _): NSColor.black.withAlphaComponent(0.4)
        case (true, true, _): NSColor.white.withAlphaComponent(0.06)
        case let (false, _, light?): light
        case (false, false, nil): NSColor.white.withAlphaComponent(0.4)
        case (false, true, nil): NSColor.white.withAlphaComponent(0.6)
        }
        layer?.backgroundColor = tint.cgColor
        layer?.borderColor = (isDark ? NSColor.white.withAlphaComponent(0.14)
            : NSColor.black.withAlphaComponent(0.12)).cgColor
        // Top and bottom against the sides; the 14 % even edge reads 103 over a 59 body in dark mode [V helm-vm2].
        let (end, side): (CGFloat, CGFloat) = isDark ? (0.16, 0.025) : (0.8, 0.15)
        rim?.colors = [end, side, side, end].map { NSColor.white.withAlphaComponent($0).cgColor }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
