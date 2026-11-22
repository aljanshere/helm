import AppKit
import HelmCore
import ImageIO

/// Icons that show content: a color's swatch and a picture's thumbnail, at the row icon size.
@MainActor
enum ContentIcon {
    private static let size = NSSize(width: Tokens.rowIconSize, height: Tokens.rowIconSize)
    private static let radius: CGFloat = 6
    /// The square's 44 pixels on the short side of a picture up to 3 times as wide as tall, which fills it.
    private nonisolated static let pixels = 132
    private static let thumbnails = NSCache<NSURL, NSImage>()

    static func color(_ value: ColorValue) -> NSColor {
        NSColor(
            srgbRed: CGFloat(value.red) / 255, green: CGFloat(value.green) / 255, blue: CGFloat(value.blue) / 255,
            alpha: CGFloat(value.alpha) / 255
        )
    }

    static func swatch(_ text: String) -> NSImage {
        let fill = ColorValue(text).map(color) ?? .clear
        return NSImage(size: size, flipped: false) { rect in
            fill.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
    }

    /// The type filter's Text and Images icons, which the target draws as even 1.3-point outlines with no SF Symbol
    /// match: a T with end ticks and a foot, and a square frame with a sun and a hill [V m1-vm1]. Points on a 24 grid.
    static func outline(_ name: String) -> NSImage? {
        let draw: (() -> Void)? = switch name {
        case "T":
            {
                stroke([(4, 7), (4, 4), (20, 4), (20, 7)])
                stroke([(9, 20), (15, 20)])
                stroke([(12, 4), (12, 20)])
            }
        case "photo":
            {
                NSBezierPath(roundedRect: NSRect(x: 3, y: 3, width: 18, height: 18), xRadius: 2, yRadius: 2).stroke()
                NSBezierPath(ovalIn: NSRect(x: 7.5, y: 7.5, width: 3, height: 3)).stroke()
                stroke([(21, 15), (16.5, 10.5), (6, 21)])
            }
        default: nil
        }
        guard let draw else { return nil }
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: true) { rect in
            let grid = NSAffineTransform()
            grid.scale(by: rect.width / 24)
            grid.concat()
            NSBezierPath.defaultLineWidth = 2
            NSBezierPath.defaultLineCapStyle = .round
            NSBezierPath.defaultLineJoinStyle = .round
            NSColor.black.setStroke()
            draw()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func stroke(_ points: [(CGFloat, CGFloat)]) {
        let path = NSBezierPath()
        for (index, point) in points.enumerated() {
            let at = NSPoint(x: point.0, y: point.1)
            if index == 0 { path.move(to: at) } else { path.line(to: at) }
        }
        path.stroke()
    }

    /// Decodes off the main thread; a thumbnail not cached yet comes later through `loaded`.
    static func thumbnail(_ url: URL, loaded: @escaping @MainActor (NSImage) -> Void) -> NSImage? {
        if let image = thumbnails.object(forKey: url as NSURL) { return image }
        Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: pixels,
                      kCGImageSourceCreateThumbnailWithTransform: true
                  ] as CFDictionary) else { return }
            await MainActor.run {
                let image = rounded(cgImage)
                thumbnails.setObject(image, forKey: url as NSURL)
                loaded(image)
            }
        }
        return nil
    }

    /// Filling the icon square, cropped to its middle, with the tile's rounded corners.
    private static func rounded(_ cgImage: CGImage) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            let width = CGFloat(cgImage.width)
            let height = CGFloat(cgImage.height)
            let scale = max(rect.width / width, rect.height / height)
            let drawn = NSRect(
                x: rect.midX - width * scale / 2, y: rect.midY - height * scale / 2,
                width: width * scale, height: height * scale
            )
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).addClip()
            NSGraphicsContext.current?.cgContext.draw(cgImage, in: drawn)
            return true
        }
    }
}
