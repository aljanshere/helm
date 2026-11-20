import AppKit
import HelmCore
import SwiftUI

@MainActor
enum TileIcon {
    private static let size = NSSize(width: Tokens.rowIconSize, height: Tokens.rowIconSize)
    private static let radius: CGFloat = 6
    /// Measured on the symbol image, which pads the glyph by about 3 points, so only a glyph wider than about
    /// 15 points shrinks.
    private static let glyphBox: CGFloat = 18
    /// Palette symbols draw extra layers under a dark appearance (`face.smiling` fills its face), so the white glyph
    /// always draws in the light appearance.
    private static let glyphAppearance = NSAppearance(named: .aqua)
    private static var cache: [String: NSImage] = [:]

    /// The drawing handler runs at draw time, so the tile follows the appearance of the view that draws it.
    static func image(symbol: String, group: TileGroup) -> NSImage {
        let key = "\(symbol)/\(group)"
        if let image = cache[key] { return image }
        let configuration = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        let fill = fill(for: group)
        let image = NSImage(size: size, flipped: false) { rect in
            let bottom = fill.usingColorSpace(.sRGB) ?? fill
            let top = bottom.blended(withFraction: 0.15, of: .white) ?? bottom
            NSGradient(starting: top, ending: bottom)?
                .draw(in: NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius), angle: -90)
            if let glyph {
                // A wide symbol shrinks to the glyph box, so it stays inside the tile.
                let scale = min(1, glyphBox / max(glyph.size.width, glyph.size.height))
                let drawn = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
                let origin = NSPoint(x: rect.midX - drawn.width / 2, y: rect.midY - drawn.height / 2)
                (glyphAppearance ?? NSAppearance.currentDrawing()).performAsCurrentDrawingAppearance {
                    glyph.draw(in: NSRect(origin: origin, size: drawn))
                }
            }
            return true
        }
        cache[key] = image
        return image
    }

    /// The one table of tile colors: each command group's fill.
    static func fill(for group: TileGroup) -> NSColor {
        switch group {
        case .helm, .menuBar: Tokens.tileGray
        case .system: Tokens.red
        case .aiChat: Tokens.tilePink
        case .clipboard, .files: Tokens.tileBlue
        case .snippets: Tokens.tileOrange
        case .notes, .emoji: Tokens.tileYellow
        case .quicklinks: Tokens.tileGreen
        case .windows: Tokens.tileIndigo
        case .color: Tokens.tilePurple
        }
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
        case .tile(let symbol, let group): TileIcon.image(symbol: symbol, group: group)
        case .swatch(let color): ContentIcon.swatch(color)
        case .thumbnail(let url): NSImage(contentsOf: url) ?? NSImage()
        }
        if case .symbol = self { return source }
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        return NSImage(size: source.size, flipped: false) { rect in
            (appearance ?? NSAppearance.currentDrawing()).performAsCurrentDrawingAppearance { source.draw(in: rect) }
            return true
        }
    }
}
