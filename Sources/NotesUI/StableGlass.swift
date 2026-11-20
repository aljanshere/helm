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
/// tint that darkens it in dark mode and lightens it in light mode (see docs/spec.md, Material).
public final class PanelSurface: NSVisualEffectView {
    public init(cornerRadius: CGFloat, content: NSView) {
        super.init(frame: .zero)
        material = .popover
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        for view in [PanelTint(), content] {
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

private final class PanelTint: NSView {
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        layer?.backgroundColor = (isDark ? NSColor.black.withAlphaComponent(0.35)
            : NSColor.white.withAlphaComponent(0.6)).cgColor
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
