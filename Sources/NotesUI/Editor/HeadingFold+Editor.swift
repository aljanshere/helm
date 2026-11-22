import AppKit
import NotesCore

/// The editor's folded headings, keyed by paragraph start offset.
struct EditorFolds {
    /// Persisted keys (`HeadingFold.keys`) of the folded headings.
    var folded: Set<String> = []
    /// Every heading's key by its paragraph start.
    var keys: [Int: String] = [:]
    /// Paragraph starts the folds hide; TextKit skips these paragraphs.
    var hidden: Set<Int> = []
    /// The heading under the pointer, whose chevron shows.
    var hovered: Int?

    var foldedStarts: [Int] {
        keys.filter { folded.contains($0.value) }.map(\.key)
    }
}

extension NotesTextView: @preconcurrency NSTextContentStorageDelegate {
    /// The chevron's box: 16 points wide, one line tall, its left edge 22 points left of the text.
    static let chevronWidth: CGFloat = 16
    static let chevronOffset: CGFloat = 22
    /// Pointer moves over the editor, for the hovered heading's chevron.
    static let foldTracking: NSTrackingArea.Options = [
        .mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect
    ]

    func textContentManager(
        _ textContentManager: NSTextContentManager, shouldEnumerate textElement: NSTextElement,
        options: NSTextContentManager.EnumerationOptions
    ) -> Bool {
        guard let start = textElement.elementRange?.location else { return true }
        let document = textContentManager.documentRange.location
        return !folds.hidden.contains(textContentManager.offset(from: document, to: start))
    }

    /// A heading's chevron shows while the pointer is on the heading's line.
    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let hovered = heading(atY: convert(event.locationInWindow, from: nil))
        guard hovered != folds.hovered else { return }
        folds.hovered = hovered
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        guard folds.hovered != nil else { return }
        folds.hovered = nil
        needsDisplay = true
    }

    /// Re-reads the headings after a load or an edit and re-lays out the text when what is hidden changed.
    func updateFolds() {
        guard let textStorage else { return }
        let string = string as NSString
        var starts: [Int] = []
        var levels: [Int?] = []
        var titles: [String] = []
        string.enumerateSubstrings(
            in: NSRange(location: 0, length: string.length), options: [.byParagraphs, .substringNotRequired]
        ) { _, range, _, _ in
            starts.append(range.location)
            let block = range.location < textStorage.length
                ? textStorage.attribute(.noteBlock, at: range.location, effectiveRange: nil) as? BlockAttr : nil
            if case let .heading(level) = block {
                levels.append(level)
                titles.append(string.substring(with: range))
            } else {
                levels.append(nil)
            }
        }
        let headings = levels.indices.filter { levels[$0] != nil }
        folds.keys = Dictionary(
            uniqueKeysWithValues: zip(headings.map { starts[$0] }, HeadingFold.keys(titles: titles))
        )
        let folded = Set(headings.filter { folds.folded.contains(folds.keys[starts[$0]] ?? "") })
        let hidden = Set(HeadingFold.hidden(levels: levels, folded: folded).map { starts[$0] })
        guard hidden != folds.hidden else { return needsDisplay = true }
        folds.hidden = hidden
        invalidateAllFragments()
    }

    /// Folds or opens the heading at `start` and reports the new folded set.
    func toggleFold(at start: Int) {
        guard let key = folds.keys[start] else { return }
        if folds.folded.remove(key) == nil { folds.folded.insert(key) }
        updateFolds()
        onFoldChange(folds.folded)
    }

    /// The shown heading paragraph start whose line box spans `point`'s height (view coordinates), if any.
    func heading(atY point: NSPoint) -> Int? {
        folds.keys.keys.first { start in
            guard !folds.hidden.contains(start), let rect = chevronRect(for: start) else { return false }
            return rect.minY <= point.y && point.y < rect.maxY
        }
    }

    /// Headings whose chevron shows: the hovered one and every shown folded one.
    var chevronStarts: Set<Int> {
        Set([folds.hovered].compactMap { $0 } + folds.foldedStarts.filter { !folds.hidden.contains($0) })
    }

    /// The heading whose chevron contains `point`; a click there needs no hover first.
    func chevronHit(_ point: NSPoint) -> Int? {
        (chevronStarts.union([heading(atY: point)].compactMap { $0 }))
            .first { chevronRect(for: $0)?.contains(point) ?? false }
    }

    func chevronRect(for start: Int) -> NSRect? {
        guard let textLayoutManager, let contentManager = textLayoutManager.textContentManager,
              let location = contentManager.location(contentManager.documentRange.location, offsetBy: start),
              let fragment = textLayoutManager.textLayoutFragment(for: location),
              let line = fragment.textLineFragments.first
        else { return nil }
        let frame = fragment.layoutFragmentFrame
        return NSRect(
            x: textContainerOrigin.x + frame.minX - Self.chevronOffset,
            y: textContainerOrigin.y + frame.minY + line.typographicBounds.minY,
            width: Self.chevronWidth, height: line.typographicBounds.height
        )
    }

    /// The chevron in 40% text colour, pointing down, or right while folded: a 1.6-point round stroke, 14-point box.
    func drawChevrons() {
        for start in chevronStarts {
            guard let rect = chevronRect(for: start) else { continue }
            let scale = 14.0 / 16
            let path = NSBezierPath()
            path.move(to: NSPoint(x: -4, y: -1.5))
            path.line(to: NSPoint(x: 0, y: 2.5))
            path.line(to: NSPoint(x: 4, y: -1.5))
            var transform = AffineTransform(translationByX: rect.midX, byY: rect.midY)
            transform.scale(scale)
            if folds.folded.contains(folds.keys[start] ?? "") { transform.rotate(byDegrees: -90) }
            path.transform(using: transform)
            path.lineWidth = 1.6 * scale
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            NSColor.labelColor.withAlphaComponent(0.4).setStroke()
            path.stroke()
        }
    }
}

extension NotesEditor.Coordinator {
    /// Folded headings' keys per note id, so a fold survives switching notes and relaunching.
    static let collapsedHeadingsKey = "notes-collapsed-headings"

    static func collapsedHeadings(_ defaults: UserDefaults = .standard) -> [String: [String]] {
        defaults.dictionary(forKey: collapsedHeadingsKey) as? [String: [String]] ?? [:]
    }

    func saveFolds(_ folded: Set<String>, defaults: UserDefaults = .standard) {
        guard let noteId else { return }
        var all = Self.collapsedHeadings(defaults)
        all[noteId] = folded.isEmpty ? nil : folded.sorted()
        defaults.set(all, forKey: Self.collapsedHeadingsKey)
    }
}
