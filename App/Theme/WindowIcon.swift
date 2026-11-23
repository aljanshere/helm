import AppKit
import HelmCore
import SwiftUI

/// A window command's icon: a blue tile with a white glyph. A command that places the window draws the part of the
/// screen it goes to, from its rectangle in fractions of the screen; the rest draw a symbol.
@MainActor
enum WindowIcon {
    private static let side = Tokens.rowIconSize
    /// The tile's corners are continuous, so its radius reads smaller than the round corners of the other tiles.
    private static let tileShape = RoundedRectangle(cornerRadius: 5.5, style: .continuous)
    private static let top = NSColor(srgbRed: 0x56 / 255, green: 0xC2 / 255, blue: 0xFF / 255, alpha: 1)
    private static let bottom = NSColor(srgbRed: 0x13 / 255, green: 0x8A / 255, blue: 0xF2 / 255, alpha: 1)
    /// The screen the region glyph fills, inset from the tile's edges.
    private static let screen = CGRect(x: 0, y: 0, width: side, height: side).insetBy(dx: 3.6, dy: 3.6)
    private static let regionRadius: CGFloat = 2
    private static var cache: [WindowCommand: NSImage] = [:]

    static func image(_ command: WindowCommand) -> NSImage {
        if let image = cache[command] { return image }
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSGradient(starting: top, ending: bottom)?
                .draw(in: NSBezierPath(cgPath: tileShape.path(in: rect).cgPath), angle: -45)
            NSColor.white.setFill()
            if let region = region(of: command) {
                let frame = CGRect(
                    x: screen.minX + region.minX * screen.width, y: screen.minY + region.minY * screen.height,
                    width: region.width * screen.width, height: region.height * screen.height
                )
                NSBezierPath(roundedRect: frame, xRadius: regionRadius, yRadius: regionRadius).fill()
            } else {
                drawSymbol(of: command, in: rect)
            }
            return true
        }
        cache[command] = image
        return image
    }

    /// Center and Reasonable Size keep or pick a size, so their glyphs show a typical window in the middle. A
    /// one-third glyph is drawn 39.5% wide, not 33.3%, so the narrow bar reads at 22 points.
    private static func region(of command: WindowCommand) -> CGRect? {
        switch command {
        case .center: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)
        case .reasonableSize: CGRect(x: 0.13, y: 0.13, width: 0.74, height: 0.74)
        case .firstThird: CGRect(x: 0, y: 0, width: 0.395, height: 1)
        case .centerThird: CGRect(x: 0.3025, y: 0, width: 0.395, height: 1)
        case .lastThird: CGRect(x: 0.605, y: 0, width: 0.395, height: 1)
        default: command.tile
        }
    }

    /// Commands whose glyph is one SF Symbol in the middle of the tile, with its point size.
    private static let symbols: [WindowCommand: (String, CGFloat)] = [
        .maximizeHeight: ("arrow.up.and.down", 12),
        .maximizeWidth: ("arrow.left.and.right", 12),
        .makeLarger: ("plus", 12),
        .makeSmaller: ("minus", 12),
        .moveLeft: ("arrow.left", 12),
        .moveRight: ("arrow.right", 12),
        .moveUp: ("arrow.up", 12),
        .moveDown: ("arrow.down", 12),
        .toggleFullscreen: ("arrow.up.left.and.arrow.down.right", 11),
        .minimize: ("dock.arrow.down.rectangle", 11),
        .resizeWindow: ("arrow.up.backward.and.arrow.down.forward", 11),
        .moveWindow: ("arrow.up.and.down.and.arrow.left.and.right", 12)
    ]

    private static func drawSymbol(of command: WindowCommand, in rect: CGRect) {
        let middle = CGPoint(x: rect.midX, y: rect.midY)
        // A display move's arrow sits in the middle of the display's screen, above the stand.
        let screenMiddle = CGPoint(x: rect.midX, y: 12.5)
        if let (symbol, size) = symbols[command] {
            draw(symbol, size: size, at: middle)
            return
        }
        switch command {
        case .maximize: drawDiagonalArrows()
        case .almostMaximize: drawDiagonalArrows(inset: 1.5)
        // The symbol pads its box below the circle, so it moves up to look centered.
        case .restore: draw("arrow.counterclockwise", size: 13, at: CGPoint(x: middle.x, y: middle.y + 1))
        case .nextDisplay:
            drawDisplay()
            draw("arrow.right", size: 9, at: screenMiddle)
        case .previousDisplay:
            drawDisplay()
            draw("arrow.left", size: 9, at: screenMiddle)
        case .minimizeOnDisplay:
            drawDisplay()
            draw("arrow.down", size: 9, at: screenMiddle)
        default: break
        }
    }

    private static func draw(_ symbol: String, size: CGFloat, at center: CGPoint) {
        let configuration = NSImage.SymbolConfiguration(pointSize: size, weight: .bold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        guard let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        let origin = CGPoint(x: center.x - glyph.size.width / 2, y: center.y - glyph.size.height / 2)
        // Palette symbols draw extra layers under a dark appearance, as in `TileIcon`.
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            glyph.draw(in: CGRect(origin: origin, size: glyph.size))
        }
    }

    /// One diagonal line with a head at each end, in the tile's points, y up, `inset` points shorter at each end.
    /// The symbol with this shape leaves a gap in the middle.
    private static func drawDiagonalArrows(inset: CGFloat = 0) {
        let low = 6.1 + inset
        let high = 15.9 - inset
        let head = 4.8 - inset / 2
        let arrows = NSBezierPath()
        arrows.move(to: CGPoint(x: low, y: low))
        arrows.line(to: CGPoint(x: high, y: high))
        for (corner, sign) in [(CGPoint(x: high, y: high), -1.0), (CGPoint(x: low, y: low), 1.0)] {
            arrows.move(to: CGPoint(x: corner.x + sign * head, y: corner.y))
            arrows.line(to: corner)
            arrows.line(to: CGPoint(x: corner.x, y: corner.y + sign * head))
        }
        arrows.lineWidth = 1.5
        arrows.lineCapStyle = .round
        arrows.lineJoinStyle = .round
        NSColor.white.setStroke()
        arrows.stroke()
    }

    /// The outline of a display with its stand, in the tile's points, y up.
    private static func drawDisplay() {
        let outline = NSBezierPath(roundedRect: CGRect(x: 3, y: 6, width: 16, height: 13), xRadius: 2, yRadius: 2)
        let glass = CGRect(x: 4.5, y: 7.5, width: 13, height: 10)
        outline.append(NSBezierPath(roundedRect: glass, xRadius: 0.5, yRadius: 0.5))
        outline.windingRule = .evenOdd
        outline.fill()
        NSBezierPath(rect: CGRect(x: 9, y: 5, width: 4, height: 1)).fill()
        NSBezierPath(roundedRect: CGRect(x: 6, y: 3, width: 10, height: 2), xRadius: 1, yRadius: 1).fill()
    }
}
