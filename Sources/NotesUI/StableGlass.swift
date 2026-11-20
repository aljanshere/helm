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

/// The rounded behind-window surface under Helm's panels, with `content` filling it: the `.popover` material under a
/// tint that darkens it in dark mode and lightens it in light mode (see docs/spec.md, Material). A `popover` surface
/// floats over another Helm window: a lighter tint and a 1-point edge. Every surface carries a rounded mask the
/// window's shadow follows.
public final class PanelSurface: NSVisualEffectView {
    public init(cornerRadius: CGFloat, content: NSView, popover: Bool = false) {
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
        for view in [PanelTint(cornerRadius: cornerRadius, popover: popover), content] {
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
    private let popover: Bool

    init(cornerRadius: CGFloat, popover: Bool) {
        self.popover = popover
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = popover ? 1 : 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let tint = switch (isDark, popover) {
        case (true, false): NSColor.black.withAlphaComponent(0.35)
        case (false, false): NSColor.white.withAlphaComponent(0.6)
        case (true, true): NSColor.white.withAlphaComponent(0.06)
        case (false, true): NSColor.white.withAlphaComponent(0.85)
        }
        layer?.backgroundColor = tint.cgColor
        layer?.borderColor = (isDark ? NSColor.white.withAlphaComponent(0.14)
            : NSColor.black.withAlphaComponent(0.12)).cgColor
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
