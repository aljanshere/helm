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

    /// A letter in the regular serif face, as a glyph cut to its ink: the Text Only option's "T", 12 points tall and
    /// as light as the target's [V helm-vm2].
    static func letter(_ text: String) -> NSImage {
        let base = NSFont.systemFont(ofSize: 17, weight: .regular)
        let font = base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: 17) } ?? base
        let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.black])
        let ink = string.boundingRect(with: .zero, options: [.usesDeviceMetrics])
        let image = NSImage(size: NSSize(width: ceil(ink.width), height: ceil(ink.height)), flipped: false) { _ in
            string.draw(with: NSRect(origin: NSPoint(x: -ink.minX, y: -ink.minY), size: .zero), options: [])
            return true
        }
        image.isTemplate = true
        return image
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
