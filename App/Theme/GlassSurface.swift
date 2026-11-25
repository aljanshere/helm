import AppKit
import HelmCore
import NotesUI

/// A window whose glass Settings › Theme picks: the launcher, the notes window, and the borderless popovers. The glass
/// is the window's content view with `glassContent` inside it, so each glass keeps the view tree it had before the
/// theme existed, and Clear draws each window as before, pixel for pixel: a borderless window takes its shape from
/// `PanelSurface` only while that is its content view.
@MainActor
protocol GlassWindow: NSWindow {
    var glassContent: NSView { get }
    var glassCornerRadius: CGFloat { get }
    var clearGlass: ClearGlass { get }
}

extension GlassWindow {
    var clearGlass: ClearGlass { .panel() }

    /// Puts `GlassSurface.glass` under the content. A change moves the content into the new glass with its frame,
    /// resizing, and focus. A content set after the glass was built, as `ActionPanelWindow.host` does, gets a new one.
    func showGlass() {
        let glass = GlassSurface.glass
        if GlassSurface.shown(in: contentView) == glass, let contentView, glassContent.isDescendant(of: contentView) {
            return
        }
        let content = glassContent
        let (wasShown, frame, mask) = (content.superview != nil, content.frame, content.autoresizingMask)
        let focus = firstResponder as? NSView
        content.removeFromSuperview()
        contentView = GlassSurface.make(
            glass, frame: contentView?.frame ?? .zero, cornerRadius: glassCornerRadius, clear: clearGlass,
            content: content
        )
        guard wasShown else { return }
        content.frame = frame
        content.autoresizingMask = mask
        if let focus, focus.isDescendant(of: content) { makeFirstResponder(focus) }
    }
}

/// A surface's look under the Clear glass, as each surface drew it before the theme existed.
enum ClearGlass {
    /// The launcher's surface; see `PanelSurface`.
    case panel(popover: Bool = false, lightTint: NSColor? = nil, edge: PanelEdge = .even)
    /// Untinted system Liquid Glass.
    case system
}

/// A surface inside a window's view tree whose glass Settings › Theme picks: `showGlass` swaps the glass under
/// `content` in place, for a surface that is not its window's content view or whose Clear look is system glass, which
/// does not shape its window as `PanelSurface` does.
final class ThemeSurface: NSView {
    private let cornerRadius: CGFloat
    private let clear: ClearGlass
    private let content: NSView

    init(cornerRadius: CGFloat, clear: ClearGlass = .panel(), content: NSView) {
        self.cornerRadius = cornerRadius
        self.clear = clear
        self.content = content
        super.init(frame: .zero)
        showGlass()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func showGlass() {
        let glass = GlassSurface.glass
        guard GlassSurface.shown(in: subviews.first) != glass else { return }
        let focus = window?.firstResponder as? NSView
        subviews.first?.removeFromSuperview()
        content.removeFromSuperview()
        let surface = GlassSurface.make(
            glass, frame: bounds, cornerRadius: cornerRadius, clear: clear, content: content
        )
        surface.frame = bounds
        surface.autoresizingMask = [.width, .height]
        addSubview(surface)
        // A content that draws by the glass, as an AI Chat pane's fill does, redraws for the new one.
        content.needsDisplay = true
        if let focus, focus.isDescendant(of: content) { window?.makeFirstResponder(focus) }
    }

    /// A surface out of every window while the theme changed, as a collapsed AI Chat pane is, catches up on showing.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        showGlass()
    }
}

enum GlassSurface {
    /// Set by Settings › Theme before any window is built.
    @MainActor static var glass = ThemeGlass.clear

    /// `frame` is the window's content frame the glass replaces.
    @MainActor static func make(
        _ glass: ThemeGlass, frame: NSRect, cornerRadius: CGFloat, clear: ClearGlass = .panel(), content: NSView
    ) -> NSView {
        // System glass pins its content with constraints and turns this off; the other glasses size it by its mask.
        content.translatesAutoresizingMaskIntoConstraints = true
        return switch (glass, clear) {
        case let (.clear, .panel(popover, lightTint, edge)): PanelSurface(
            cornerRadius: cornerRadius, content: content, popover: popover, lightTint: lightTint, edge: edge
        )
        case (.clear, .system): SystemGlass(cornerRadius: cornerRadius, content: content)
        case (.dark, _): DarkGlass(frame: frame, cornerRadius: cornerRadius, content: content)
        }
    }

    static func shown(in view: NSView?) -> ThemeGlass? {
        switch view {
        case is PanelSurface, is SystemGlass: .clear
        case is DarkGlass: .dark
        default: nil
        }
    }
}

private final class SystemGlass: NSGlassEffectView {
    init(cornerRadius: CGFloat, content: NSView) {
        super.init(frame: .zero)
        self.cornerRadius = cornerRadius
        contentView = content
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

/// Notes' glass before the theme: Liquid Glass tinted black at 45 % in dark mode and white at 35 % in light mode,
/// measured against the reference over the same backdrop, with `DarkShade` over it.
/// It is built at its final size: `NSGlassEffectView` sizes its `contentView` only at the next layout, so content
/// put into a smaller one grows by the difference then and leaves the window.
private final class DarkGlass: NSView {
    init(frame: NSRect, cornerRadius: CGFloat, content: NSView) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        let glass = StableGlass(frame: bounds)
        glass.autoresizingMask = [.width, .height]
        glass.cornerRadius = cornerRadius
        glass.tintColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? .black.withAlphaComponent(0.45) : .white.withAlphaComponent(0.35)
        }
        let inside = NSView(frame: glass.bounds)
        inside.autoresizingMask = [.width, .height]
        for view in [DarkShade(), content] {
            view.frame = inside.bounds
            view.autoresizingMask = [.width, .height]
            inside.addSubview(view)
        }
        glass.contentView = inside
        addSubview(glass)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }
}

/// Over the dark glass in dark mode: black at 64 % at the top, fading to clear at the middle (measured).
private final class DarkShade: NSView {
    override func draw(_ dirtyRect: NSRect) {
        guard effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua else { return }
        let top = NSRect(x: 0, y: bounds.midY, width: bounds.width, height: bounds.height / 2)
        NSGradient(starting: .black.withAlphaComponent(0), ending: .black.withAlphaComponent(0.64))?
            .draw(in: top, angle: 90)
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
