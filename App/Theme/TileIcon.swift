import AppKit
import HelmCore

@MainActor
enum TileIcon {
    private static let size = NSSize(width: Tokens.rowIconSize, height: Tokens.rowIconSize)
    private static let radius: CGFloat = 6
    private static var cache: [String: NSImage] = [:]

    /// The drawing handler runs at draw time, so the tile follows the appearance of the view that draws it.
    static func image(symbol: String, color: TileColor) -> NSImage {
        let key = "\(symbol)/\(color)"
        if let image = cache[key] { return image }
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        let fill = switch color {
        case .red: Tokens.red
        }
        let image = NSImage(size: size, flipped: false) { rect in
            fill.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            if let glyph {
                let origin = NSPoint(x: rect.midX - glyph.size.width / 2, y: rect.midY - glyph.size.height / 2)
                glyph.draw(in: NSRect(origin: origin, size: glyph.size))
            }
            return true
        }
        cache[key] = image
        return image
    }
}
