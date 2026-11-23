import AppKit

/// The caret and the text beside it as the screen shows them, in global points, read from a capture of the field's
/// area. The text is what `typed`, the rect of the text before the caret, covers. With none before it, the text is
/// what follows the caret, as an empty field's placeholder does. The capture repeats while the caret blinks off. A
/// desktop gets no reading, because a screen area there can show its owner's windows.
func drawnCaret(field: CGRect, caret: CGRect, typed: CGRect?) -> [String: Any]? {
    guard !onDesktop else { return nil }
    // The reading takes the first and last rows as background. So a field that draws its own edge loses 2 points
    // there and 4 at each side, where a rounded corner's stroke reaches, but never the caret. A field no taller than
    // its line gains 2 points around the line. So does a field whose line starts at its top edge, where the trimmed
    // capture cuts into the caret and gives no reading.
    let fitted = min(2, (field.height - caret.height - 4) / 2)
    for trim in fitted > -2 ? [fitted, -2] : [fitted] {
        if let reading = drawnCaret(field: field, caret: caret, typed: typed, trim: trim) { return reading }
    }
    return nil
}

private func drawnCaret(field: CGRect, caret: CGRect, typed: CGRect?, trim: CGFloat) -> [String: Any]? {
    let side = max(0, trim * 2)
    let left = min(side, max(0, caret.minX - field.minX - 2))
    let inner = CGRect(
        x: field.minX + left, y: field.minY + trim, width: field.width - left - side, height: field.height - 2 * trim
    )
    let area = CGRect(
        x: inner.minX.rounded(.up), y: inner.minY.rounded(.up), width: inner.width.rounded(.down) - 1,
        height: inner.height.rounded(.down) - 1
    )
    let path = "\(laneFolder())/shots/caret.png"
    try? FileManager.default.createDirectory(
        atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true
    )
    for _ in 0..<12 {
        run("/usr/sbin/screencapture", ["-x", "-R", "\(area.minX),\(area.minY),\(area.width),\(area.height)", path])
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil), let luma = grayPixels(image) else {
            return nil
        }
        let scale = CGFloat(image.width) / area.width
        let start = Int(((caret.minX - area.minX - 2) * scale).rounded())
        let columns = max(0, start)..<min(image.width, start + Int(5 * scale))
        let first = typed.map { max(0, Int(($0.minX - area.minX) * scale)) }
        let text = first.map { min($0, columns.lowerBound)..<columns.lowerBound }
            ?? columns.upperBound..<min(image.width, columns.upperBound + Int(100 * scale))
        let reading = DrawnCaret(
            luma: luma, width: image.width, caretColumns: columns,
            minimumRows: Int(max(8, caret.height * 0.85) * scale), textColumns: text
        )
        guard let reading else {
            usleep(130_000)
            continue
        }
        func rows(_ range: Range<Int>) -> [String: Double] {
            ["y": area.minY + CGFloat(range.lowerBound) / scale, "height": CGFloat(range.count) / scale]
        }
        return [
            "caret": rows(reading.caret), "text": rows(reading.text), "offset": reading.offset / scale,
            "scale": scale, "clipped": reading.text.lowerBound <= 1 || reading.text.upperBound >= image.height - 1
        ]
    }
    return nil
}

private func grayPixels(_ image: CGImage) -> [UInt8]? {
    var pixels = [UInt8](repeating: 0, count: image.width * image.height)
    let drawn = pixels.withUnsafeMutableBytes { buffer in
        guard let context = CGContext(
            data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return false }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return true
    }
    return drawn ? pixels : nil
}
