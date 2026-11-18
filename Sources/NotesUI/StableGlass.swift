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

/// the target app Notes' window surface: the `.headerView` behind-window material, which tracks the target app's measured backdrop
/// response (≈ 17 + 0.22 × backdrop, dark appearance) far closer than any tinted glass.
public final class PanelSurface: NSVisualEffectView {
    public init(cornerRadius: CGFloat, content: NSView) {
        super.init(frame: .zero)
        material = .headerView
        blendingMode = .behindWindow
        state = .active
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        content.frame = bounds
        content.autoresizingMask = [.width, .height]
        addSubview(content)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}
