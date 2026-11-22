import AppKit
import HelmCore

/// A small map of the connected displays with each layout entry's tile and app icon, beside the layout editor.
final class LayoutPreviewView: NSView {
    struct Tile {
        let frame: CGRect
        let icon: NSImage
        let title: String
    }

    private static let height: CGFloat = 140
    private static let iconSize: CGFloat = 16

    private var displays: [CGRect] = []
    private var tiles: [Tile] = []

    init() {
        super.init(frame: .zero)
        heightAnchor.constraint(equalToConstant: Self.height).isActive = true
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityIdentifier("helm.layout.preview")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { false }

    /// Frames are Cocoa screen frames; the map keeps their arrangement.
    func show(displays: [CGRect], tiles: [Tile]) {
        self.displays = displays
        self.tiles = tiles
        let names = tiles.isEmpty ? "no windows" : tiles.map(\.title).joined(separator: ", ")
        setAccessibilityLabel("Preview: \(names)")
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let world = displays.reduce(nil, { $0?.union($1) ?? $1 }), world.width > 0, world.height > 0 else {
            return
        }
        let scale = min(bounds.width / world.width, bounds.height / world.height)
        let origin = CGPoint(x: bounds.minX, y: bounds.maxY - world.height * scale)
        let map = { (rect: CGRect) in
            CGRect(
                x: origin.x + (rect.minX - world.minX) * scale, y: origin.y + (rect.minY - world.minY) * scale,
                width: rect.width * scale, height: rect.height * scale
            )
        }
        for display in displays {
            let path = NSBezierPath(roundedRect: map(display).insetBy(dx: 1, dy: 1), xRadius: 6, yRadius: 6)
            Tokens.selection5.setFill()
            path.fill()
            Tokens.border.setStroke()
            path.stroke()
        }
        for tile in tiles {
            let rect = map(tile.frame).insetBy(dx: 3, dy: 3)
            let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
            NSColor.controlAccentColor.withAlphaComponent(0.25).setFill()
            path.fill()
            NSColor.controlAccentColor.setStroke()
            path.stroke()
            let side = min(Self.iconSize, rect.width - 4, rect.height - 4)
            guard side > 4 else { continue }
            tile.icon.draw(in: CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side))
        }
    }
}
