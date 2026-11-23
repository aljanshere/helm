import AppKit
import NotesUI

/// The notes window's soft, wide shadow, drawn in a child window `margin` larger on each side, because a window cannot
/// draw outside its frame. Nothing is drawn under the notes window itself, or its glass would sample its own shadow.
final class NotesShadowWindow: NSWindow {
    static let margin: CGFloat = 80

    init() {
        super.init(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        setAccessibilityElement(false)
        contentView = ShadowView()
    }

    func follow(_ frame: NSRect) {
        setFrame(frame.insetBy(dx: -Self.margin, dy: -Self.margin), display: true)
    }

    /// AppKit keeps a window's top below the menu bar; the margin must reach above it while the notes window is there.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class ShadowView: NSView {
    /// Each layer as CSS writes a box shadow: y offset (down), blur, spread, colour. Alphas were measured against the
    /// reference's shadow over the same backdrop, 2 to 64 points below the window.
    private struct Shadow {
        let offset: CGFloat
        let blur: CGFloat
        let spread: CGFloat
        let color: NSColor
    }

    private static let light = [
        Shadow(offset: 0, blur: 0, spread: 0.5, color: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.07)),
        Shadow(offset: 20, blur: 54, spread: 0,
               color: NSColor(srgbRed: 0.157, green: 0.157, blue: 0.118, alpha: 0.126)),
        Shadow(offset: 3, blur: 10, spread: 0, color: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.056))
    ]
    private static let dark = [
        Shadow(offset: 0, blur: 0, spread: 0.5, color: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.165)),
        Shadow(offset: 22, blur: 60, spread: 0, color: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.15)),
        Shadow(offset: 4, blur: 14, spread: 0, color: NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.09))
    ]

    private let shadowLayers = (0..<3).map { _ in CALayer() }
    private let cutout = CAShapeLayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        shadowLayers.forEach { layer?.addSublayer($0) }
        cutout.fillRule = .evenOdd
        layer?.mask = cutout
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layout() {
        super.layout()
        update()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        update()
    }

    private func update() {
        let window = bounds.insetBy(dx: NotesShadowWindow.margin, dy: NotesShadowWindow.margin)
        let radius = Theme.windowRadius
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (layer, shadow) in zip(shadowLayers, isDark ? Self.dark : Self.light) {
            let box = window.insetBy(dx: -shadow.spread, dy: -shadow.spread)
            layer.frame = bounds
            layer.shadowPath = CGPath(roundedRect: box, cornerWidth: radius + shadow.spread,
                                      cornerHeight: radius + shadow.spread, transform: nil)
            layer.shadowColor = shadow.color.cgColor
            layer.shadowOpacity = 1
            // Core Animation's radius is about half the CSS blur, and its y axis points up.
            layer.shadowRadius = shadow.blur / 2
            layer.shadowOffset = CGSize(width: 0, height: -shadow.offset)
        }
        let path = CGMutablePath()
        path.addRect(bounds)
        path.addRoundedRect(in: window, cornerWidth: radius, cornerHeight: radius)
        cutout.frame = bounds
        cutout.path = path
        CATransaction.commit()
    }
}
