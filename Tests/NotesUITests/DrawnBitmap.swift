import AppKit

extension NSView {
    /// Pixels per point of `drawnBitmap()`.
    static let drawnScale: CGFloat = 2

    /// The view as drawn, at 2 pixels per point on every display. The display's own bitmap
    /// (`bitmapImageRepForCachingDisplay`) has 1 pixel per point on a non-Retina screen, which moves a measured row
    /// by up to a point.
    func drawnBitmap() -> NSBitmapImageRep {
        let wide = Int((bounds.width * Self.drawnScale).rounded(.up))
        let high = Int((bounds.height * Self.drawnScale).rounded(.up))
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        rep.size = NSSize(width: CGFloat(wide) / Self.drawnScale, height: CGFloat(high) / Self.drawnScale)
        cacheDisplay(in: bounds, to: rep)
        return rep
    }
}
