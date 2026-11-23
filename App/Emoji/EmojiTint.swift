import AppKit
import os

/// Each emoji's average color over its drawn pixels, which tints its selected tile. `AppDelegate` fills the cache off
/// the main thread at launch, so moving the selection reads it and never draws.
enum EmojiTint {
    private static let side = 32
    private static let colors = OSAllocatedUnfairLock<[String: CGColor]>(initialState: [:])

    /// A miss, only when the grid opens before the launch pass reached this emoji, draws it on the calling thread.
    static func color(of emoji: String) -> CGColor {
        if let cached = colors.withLock({ $0[emoji] }) { return cached }
        let color = average(emoji)
        colors.withLock { $0[emoji] = color }
        return color
    }

    private static func average(_ emoji: String) -> CGColor {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = context.data else { preconditionFailure("an sRGB bitmap context is always available") }
        let font = CTFontCreateUIFontForLanguage(.system, CGFloat(side) * 0.8, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: emoji, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font as Any]
        ))
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        context.textPosition = CGPoint(x: (CGFloat(side) - bounds.width) / 2 - bounds.minX,
                                       y: (CGFloat(side) - bounds.height) / 2 - bounds.minY)
        CTLineDraw(line, context)
        let pixels = data.bindMemory(to: UInt8.self, capacity: side * side * 4)
        var sums = [0, 0, 0, 0]
        for index in 0..<side * side {
            for channel in 0..<4 { sums[channel] += Int(pixels[index * 4 + channel]) }
        }
        // Premultiplied, so dividing by the summed alpha weighs each pixel by its coverage.
        let alpha = CGFloat(max(sums[3], 1))
        return CGColor(srgbRed: CGFloat(sums[0]) / alpha, green: CGFloat(sums[1]) / alpha,
                       blue: CGFloat(sums[2]) / alpha, alpha: 1)
    }
}
