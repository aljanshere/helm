import AppKit
import SwiftUI

/// Draws a block's decoration around its paragraph's text: list marker in the gutter, quote bar, code background,
/// rule. What depends on neighbouring paragraphs (ordered number, code/quote joins) is fixed at creation;
/// `NotesTextView` re-creates the fragments around every edit.
final class BlockLayoutFragment: NSTextLayoutFragment {
    let block: BlockAttr
    private let number: Int
    private let joinsPrevious: Bool
    private let joinsNext: Bool
    private let scale: CGFloat

    init(
        textElement: NSTextElement, block: BlockAttr, number: Int, joinsPrevious: Bool, joinsNext: Bool,
        scale: CGFloat
    ) {
        self.block = block
        self.number = number
        self.joinsPrevious = joinsPrevious
        self.joinsNext = joinsNext
        self.scale = scale
        super.init(textElement: textElement, range: textElement.elementRange)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    static func decorates(_ block: BlockAttr) -> Bool {
        switch block {
        case .paragraph, .heading: false
        default: true
        }
    }

    /// 1-based number of every ordered item, by paragraph location, as `MarkdownSerializer` numbers them: earlier
    /// items at the same indent count, deeper list items and empty paragraphs (which the serializer drops) are
    /// skipped, anything else restarts the count. One forward pass; `NotesTextStorage` caches it between edits.
    static func orderedNumbers(in storage: NSAttributedString) -> [Int: Int] {
        orderedCounts(in: storage).numbers
    }

    /// `orderedNumbers`, and the count each indent has reached at the end of the text: an ordered item added there
    /// at indent `i` is number `open[i] + 1` (0 past the end of `open`).
    static func orderedCounts(in storage: NSAttributedString) -> (numbers: [Int: Int], open: [Int]) {
        var numbers: [Int: Int] = [:]
        var counts: [Int] = []
        (storage.string as NSString).enumerateSubstrings(
            in: NSRange(location: 0, length: storage.length), options: [.byParagraphs, .substringNotRequired]
        ) { _, content, paragraph, _ in
            let block = storage.attribute(.noteBlock, at: paragraph.location, effectiveRange: nil) as? BlockAttr
                ?? .paragraph
            guard let indent = block.listIndent else {
                if block != .paragraph || content.length > 0 { counts = [] }
                return
            }
            counts = Array(counts.prefix(indent + 1)) + Array(repeating: 0, count: max(0, indent + 1 - counts.count))
            guard block == .ordered(indent: indent) else {
                counts[indent] = 0
                return
            }
            counts[indent] += 1
            numbers[paragraph.location] = counts[indent]
        }
        return (numbers, counts)
    }

    // MARK: - Geometry (fragment coordinates: x = 0 at the text's leading edge, y down)

    /// The list marker's cell: one gutter wide, left of the first line's text, as tall as that line. The first line,
    /// not x = 0: the empty line after a trailing newline is laid out with the next paragraph's indent and can start
    /// the fragment further left.
    var gutterRect: CGRect {
        let width = Styler.gutter * scale
        return CGRect(x: firstLine.minX - width, y: firstLine.minY, width: width, height: firstLine.height)
    }

    private var firstLine: CGRect {
        textLineFragments.first?.typographicBounds ?? .zero
    }

    private var baseline: CGFloat {
        firstLine.minY + (textLineFragments.first?.glyphOrigin.y ?? 0)
    }

    /// The text container's full width at the fragment's height.
    private var containerRect: CGRect {
        CGRect(
            x: -layoutFragmentFrame.minX, y: 0,
            width: textLayoutManager?.textContainer?.size.width ?? 0, height: layoutFragmentFrame.height
        )
    }

    /// The text area behind a code line or beside a quote: down to the next paragraph when the block continues into
    /// it, else to the bottom of this paragraph's text (not the extra line fragment after a trailing newline).
    private var blockRect: CGRect {
        var rect = containerRect.insetBy(dx: textLayoutManager?.textContainer?.lineFragmentPadding ?? 0, dy: 0)
        if !joinsNext, let last = textLineFragments.last(where: { $0.characterRange.length > 0 }) {
            rect.size.height = last.typographicBounds.maxY
        }
        return rect
    }

    override var renderingSurfaceBounds: CGRect {
        super.renderingSurfaceBounds.union(containerRect)
    }

    // MARK: - Drawing

    override func draw(at point: CGPoint, in context: CGContext) {
        let area = blockRect.offsetBy(dx: point.x, dy: point.y)
        let gutter = gutterRect.offsetBy(dx: point.x, dy: point.y)
        switch block {
        case .bullet, .ordered, .task:
            Self.drawListMarker(block, number: number, gutter: gutter, baseline: point.y + baseline, scale: scale)
        case .quote:
            let bar = CGRect(x: area.minX, y: area.minY, width: 3 * scale, height: area.height)
            context.saveGState()
            context.clip(to: bar)
            NSColor(Theme.accent).setFill()
            joinedPath(bar, radius: 1.5 * scale).fill()
            context.restoreGState()
        case .code:
            var background = area
            if !joinsNext { background.size.height += Styler.codePadding * scale }
            drawCodeBackground(background, in: context)
        case .rule:
            NSColor.separatorColor.setFill()
            CGRect(x: area.minX, y: (gutter.midY - 0.5).rounded(), width: area.width, height: 1).fill()
        case .paragraph, .heading: break
        }
        super.draw(at: point, in: context)
    }

    /// A list item's bullet, number, or checkbox in `gutter`, the marker cell of the line on `baseline`. Also drawn
    /// by `NotesTextView` for the empty last paragraph, which has no fragment of its own.
    static func drawListMarker(_ block: BlockAttr, number: Int, gutter: CGRect, baseline: CGFloat, scale: CGFloat) {
        let markerFont = NSFont.monospacedDigitSystemFont(ofSize: Theme.bodySize * scale, weight: .regular)
        // Bullet and checkbox share a 14 pt cell at the gutter's leading edge, 8 pt before the text; the
        // number sits 0.3 em left of the text. Both centre on the first line's x-height.
        let cell = CGRect(
            x: gutter.minX, y: baseline - markerFont.xHeight / 2 - 7 * scale, width: 14 * scale, height: 14 * scale
        )
        switch block {
        case .bullet:
            NSColor(Theme.accent).setFill()
            NSBezierPath(ovalIn: cell.insetBy(dx: 4 * scale, dy: 4 * scale)).fill()
        case .ordered:
            let text = NSAttributedString(
                string: "\(number).", attributes: [.font: markerFont, .foregroundColor: NSColor(Theme.accent)]
            )
            text.draw(at: CGPoint(
                x: gutter.maxX - 4 * scale - text.size().width, y: baseline - markerFont.ascender
            ))
        case let .task(_, checked): drawCheckbox(checked, in: cell, scale: scale)
        default: break
        }
    }

    /// Unchecked: a secondary-colour outline. Checked: an accent fill with a white checkmark.
    private static func drawCheckbox(_ checked: Bool, in cell: CGRect, scale: CGFloat) {
        guard checked else {
            let inset = 0.75 * scale
            let outline = NSBezierPath(
                roundedRect: cell.insetBy(dx: inset, dy: inset), xRadius: 4 * scale - inset, yRadius: 4 * scale - inset
            )
            outline.lineWidth = 1.5 * scale
            NSColor(Theme.secondary).setStroke()
            outline.stroke()
            return
        }
        NSColor(Theme.accent).setFill()
        NSBezierPath(roundedRect: cell, xRadius: 4 * scale, yRadius: 4 * scale).fill()
        let configuration = NSImage.SymbolConfiguration(pointSize: 9 * scale, weight: .bold)
            .applying(.init(paletteColors: [.white]))
        guard let image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) else { return }
        let rect = CGRect(origin: .zero, size: image.size)
            .offsetBy(dx: cell.midX - image.size.width / 2, dy: cell.midY - image.size.height / 2)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    /// One code block is one bordered rounded rect: only its first and last lines draw its outer edges.
    private func drawCodeBackground(_ area: CGRect, in context: CGContext) {
        let radius = 8 * scale
        context.saveGState()
        context.clip(to: area)
        NSColor(Theme.foreground).withAlphaComponent(0.08).setFill()
        joinedPath(area, radius: radius).fill()
        let border = joinedPath(area.insetBy(dx: 0.5, dy: 0.5), radius: radius - 0.5)
        border.lineWidth = 1
        NSColor(Theme.foreground).withAlphaComponent(0.06).setStroke()
        border.stroke()
        context.restoreGState()
    }

    /// `rect` rounded, but stretched past the ends that join a neighbour so a caller clipped to `rect` draws one
    /// continuous shape across the block's paragraphs.
    private func joinedPath(_ rect: CGRect, radius: CGFloat) -> NSBezierPath {
        var shape = rect
        if joinsPrevious {
            shape.origin.y -= radius
            shape.size.height += radius
        }
        if joinsNext { shape.size.height += radius }
        return NSBezierPath(roundedRect: shape, xRadius: radius, yRadius: radius)
    }
}

extension NotesTextView {
    /// The empty last paragraph has no character, so no `BlockLayoutFragment`: its list block lives only in the
    /// typing attributes, and its marker is drawn here, at the caret's line.
    func drawEmptyLastItemMarker() {
        guard let textStorage = textStorage as? NotesTextStorage, let font = typingAttributes[.font] as? NSFont,
              let block = typingAttributes[.noteBlock] as? BlockAttr, let indent = block.listIndent,
              (string as NSString).paragraphRange(for: selectedRange()).length == 0,
              let origin = caretLineOrigin()
        else { return }
        let scale = CGFloat(zoom)
        let open = block == .ordered(indent: indent) ? textStorage.orderedCounts.open : []
        let number = (indent < open.count ? open[indent] : 0) + 1
        let gutter = CGRect(x: origin.x - Styler.gutter * scale, y: origin.y, width: Styler.gutter * scale, height: 0)
        // TextKit puts a line's baseline at its font's ascender, rounded, or, in a taller minimum line height, the
        // font's descender, rounded, above the line's bottom.
        let natural = font.ascender - font.descender + font.leading
        let lineHeight = (typingAttributes[.paragraphStyle] as? NSParagraphStyle)?.minimumLineHeight ?? 0
        let baseline = origin.y
            + (lineHeight > natural ? lineHeight - (-font.descender).rounded() : font.ascender.rounded())
        BlockLayoutFragment.drawListMarker(block, number: number, gutter: gutter, baseline: baseline, scale: scale)
    }
}
