import Foundation

/// The rows that the drawn caret and the text beside it cover in a gray capture of one text field, top row first.
public struct DrawnCaret: Equatable, Sendable {
    public let caret: Range<Int>
    /// From the top of the letters to their baseline, so a descender does not move the text's center.
    public let text: Range<Int>

    /// Caret center minus text center, in rows. A negative value means the caret sits above the text.
    public var offset: Double {
        Double(caret.lowerBound + caret.upperBound - text.lowerBound - text.upperBound) / 2
    }

    /// `luma` holds `width` bytes per row, and its first and last rows must show only the field's background. The
    /// caret is the tallest run of pixels of one shade in `caretColumns`. The reading is nil when that run is shorter
    /// than `minimumRows`, as while the caret blinks off, and when `textColumns` hold no ink. The text is the line of
    /// ink nearest the caret, and its baseline is the row where most of its columns end.
    public init?(luma: [UInt8], width: Int, caretColumns: Range<Int>, minimumRows: Int, textColumns: Range<Int>) {
        guard width > 0, luma.count >= width else { return nil }
        let rows = luma.count / width
        func value(_ row: Int, _ column: Int) -> Int { Int(luma[row * width + column]) }
        // A field can lie over an uneven surface, so each column's background is what its first and last rows show.
        func contrast(_ row: Int, _ column: Int) -> Int {
            min(abs(value(row, column) - value(0, column)), abs(value(row, column) - value(rows - 1, column)))
        }
        func runs(_ count: Int, where holds: (Int) -> Bool) -> [Range<Int>] {
            var found: [Range<Int>] = []
            var start = 0
            for index in 0...count {
                if index < count, holds(index) { continue }
                if index > start { found.append(start..<index) }
                start = index + 1
            }
            return found
        }

        // The caret is one flat shade, the most common one in its columns. A letter under it has another shade, so
        // it does not lengthen the run.
        var shades = [Int](repeating: 0, count: 256)
        for column in caretColumns {
            for row in 0..<rows where contrast(row, column) >= 24 { shades[value(row, column)] += 1 }
        }
        let shade = shades.indices.max { shades[$0] < shades[$1] } ?? 0
        let tallest = caretColumns.flatMap { column in
            runs(rows) { contrast($0, column) >= 24 && abs(value($0, column) - shade) <= 20 }
        }.max { $0.count < $1.count }
        guard let tallest, tallest.count >= minimumRows else { return nil }

        let peak = textColumns.reduce(0) { best, column in
            max(best, (0..<rows).reduce(0) { max($0, contrast($1, column)) })
        }
        func isInk(_ row: Int, _ column: Int) -> Bool { contrast(row, column) >= max(24, peak * 7 / 20) }
        func distance(_ line: Range<Int>) -> Int {
            abs(line.lowerBound + line.upperBound - tallest.lowerBound - tallest.upperBound)
        }
        let lines = runs(rows) { row in textColumns.contains { isInk(row, $0) } }
        guard let line = lines.min(by: { distance($0) < distance($1) }) else { return nil }
        var ends = [Int: Int]()
        for column in textColumns {
            if let end = line.last(where: { isInk($0, column) }) { ends[end, default: 0] += 1 }
        }
        guard let baseline = ends.max(by: { ($0.value, $0.key) < ($1.value, $1.key) })?.key else { return nil }
        caret = tallest
        text = line.lowerBound..<(baseline + 1)
    }
}
