import AppKit
import HelmCore
import ImageIO

/// Icons that show content: a color's swatch and a picture's thumbnail, at the row icon size.
@MainActor
enum ContentIcon {
    private static let size = NSSize(width: Tokens.rowIconSize, height: Tokens.rowIconSize)
    private static let radius: CGFloat = 6
    private nonisolated static let pixels = 44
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
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
            fill.setFill()
            path.fill()
            Tokens.border.setStroke()
            path.stroke()
            return true
        }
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

    /// Fitted into the icon square with rounded corners, as a file's icon would be.
    private static func rounded(_ cgImage: CGImage) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            let width = CGFloat(cgImage.width)
            let height = CGFloat(cgImage.height)
            let scale = min(rect.width / width, rect.height / height)
            let drawn = NSRect(
                x: rect.midX - width * scale / 2, y: rect.midY - height * scale / 2,
                width: width * scale, height: height * scale
            )
            NSBezierPath(roundedRect: drawn, xRadius: 4, yRadius: 4).addClip()
            NSGraphicsContext.current?.cgContext.draw(cgImage, in: drawn)
            return true
        }
    }
}
