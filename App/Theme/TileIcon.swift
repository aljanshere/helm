import AppKit
import HelmCore
import SwiftUI

@MainActor
enum TileIcon {
    private static let size = NSSize(width: Tokens.rowIconSize, height: Tokens.rowIconSize)
    private static let radius: CGFloat = 6
    private static var cache: [String: NSImage] = [:]

    /// The drawing handler runs at draw time, so the tile follows the appearance of the view that draws it.
    static func image(symbol: String, color: TileColor) -> NSImage {
        let key = "\(symbol)/\(color)"
        if let image = cache[key] { return image }
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        let fill = switch color {
        case .gray: Tokens.tileGray
        case .red: Tokens.red
        case .pink: Tokens.tilePink
        case .blue: Tokens.tileBlue
        case .orange: Tokens.tileOrange
        }
        let image = NSImage(size: size, flipped: false) { rect in
            let bottom = fill.usingColorSpace(.sRGB) ?? fill
            let top = bottom.blended(withFraction: 0.15, of: .white) ?? bottom
            NSGradient(starting: top, ending: bottom)?
                .draw(in: NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius), angle: -90)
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

extension HelmCore.IconRef {
    /// The icon for a SwiftUI view in `scheme`. SwiftUI draws an `NSImage` once, so a tile would keep the
    /// appearance it was first drawn in; a new image per scheme makes it follow an appearance change. Root search
    /// rows load file icons off the main thread instead. A symbol stays a template image, so SwiftUI tints it for
    /// the scheme itself; a redrawn copy would lose that and draw black.
    @MainActor func image(in scheme: ColorScheme) -> NSImage {
        let source = switch self {
        case .file(let url): NSWorkspace.shared.icon(forFile: url.path)
        case .symbol(let name): NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
        case .tile(let symbol, let color): TileIcon.image(symbol: symbol, color: color)
        }
        if case .symbol = self { return source }
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        return NSImage(size: source.size, flipped: false) { rect in
            (appearance ?? NSAppearance.currentDrawing()).performAsCurrentDrawingAppearance { source.draw(in: rect) }
            return true
        }
    }
}
