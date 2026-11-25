import AppKit
import NotesCore

/// The editor's folded headings, keyed by paragraph start offset.
struct EditorFolds {
    /// Persisted keys (`HeadingFold.keys`) of the folded headings.
    var folded: Set<String> = []
    /// Every heading's key by its paragraph start.
    var keys: [Int: String] = [:]
    /// Each paragraph's start and heading level (nil for any other block), from the last scan.
    var starts: [Int] = []
    var levels: [Int?] = []
    /// Paragraph starts the folds hide; TextKit skips these paragraphs.
    var hidden: Set<Int> = []
    /// The heading under the pointer, whose chevron shows.
    var hovered: Int?
    /// Each shown heading's chevron, by key so an edit above it keeps the same view.
    var views: [String: ChevronView] = [:]

    var foldedStarts: [Int] {
        keys.filter { folded.contains($0.value) }.map(\.key)
    }

    /// The paragraphs holding each end of `ranges`.
    func paragraphs(of ranges: [NSRange]) -> Set<Int> {
        Set(ranges.flatMap { [$0.location, max($0.location, NSMaxRange($0) - 1)] }.compactMap { location in
            starts.lastIndex { $0 <= location }
        })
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
        animateChevrons()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        guard folds.hovered != nil else { return }
        folds.hovered = nil
        animateChevrons()
    }

    /// Re-reads the headings after a load or an edit and re-lays out the text when what is hidden changed. A fold
    /// that would hide the selection or one of `revealing` opens, so no edit lands in text that does not show.
    func updateFolds(revealing: [NSRange] = []) {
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
        folds.starts = starts
        folds.levels = levels
        var folded = Set(headings.filter { folds.folded.contains(folds.keys[starts[$0]] ?? "") })
        let opened = folded.isEmpty ? [] : folds.paragraphs(of: selectedRanges.map(\.rangeValue) + revealing)
            .reduce(into: Set<Int>()) { $0.formUnion(HeadingFold.hiding($1, levels: levels, folded: folded)) }
        if !opened.isEmpty {
            folded.subtract(opened)
            folds.folded.subtract(opened.compactMap { folds.keys[starts[$0]] })
            onFoldChange(folds.folded)
            animateChevrons()
        }
        let hidden = Set(HeadingFold.hidden(levels: levels, folded: folded).map { starts[$0] })
        guard hidden != folds.hidden else { return animateChevrons() }
        folds.hidden = hidden
        invalidateAllFragments()
    }

    /// Folds or opens the heading at `start` and reports the new folded set.
    func toggleFold(at start: Int) {
        guard let key = folds.keys[start] else { return }
        if folds.folded.remove(key) == nil {
            folds.folded.insert(key)
            // A caret or selection in the section moves to the heading's end instead of opening the fold again.
            if let heading = folds.starts.firstIndex(of: start),
               !HeadingFold.hidden(levels: folds.levels, folded: [heading])
                   .isDisjoint(with: IndexSet(folds.paragraphs(of: selectedRanges.map(\.rangeValue)))) {
                setSelectedRange(NSRange(location: contentEnd(of: start), length: 0))
            }
        }
        updateFolds()
        animateChevrons()
        onFoldChange(folds.folded)
    }

    /// Another note's folds: its chevrons start fresh.
    func resetFolds(_ folded: Set<String>) {
        folds.views.values.forEach { $0.removeFromSuperview() }
        folds = EditorFolds(folded: folded)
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

    /// Keeps one chevron view per shown heading, beside its first line; runs after every layout pass (from `draw`).
    func positionChevrons() {
        let shown = Dictionary(
            folds.keys.filter { !folds.hidden.contains($0.key) }.map { ($0.value, $0.key) }
        ) { first, _ in first }
        for (key, view) in folds.views where shown[key] == nil {
            view.removeFromSuperview()
            folds.views[key] = nil
        }
        for (key, start) in shown {
            guard let rect = chevronRect(for: start) else { continue }
            let view = folds.views[key] ?? ChevronView()
            if view.superview == nil {
                view.alphaValue = chevronStarts.contains(start) ? 1 : 0
                view.angle = folds.folded.contains(key) ? -90 : 0
                addSubview(view)
                folds.views[key] = view
            }
            if view.frame != rect { view.frame = rect }
        }
    }

    /// Measured: the chevron fades in 0.14 s (ease) and turns in 0.2 s on the chrome ease curve.
    func animateChevrons() {
        let shown = chevronStarts
        for (start, key) in folds.keys {
            guard let view = folds.views[key] else { continue }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                context.timingFunction = CAMediaTimingFunction(name: .default)
                view.animator().alphaValue = shown.contains(start) ? 1 : 0
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
                view.animator().angle = folds.folded.contains(key) ? -90 : 0
            }
        }
    }
}

/// A heading's fold chevron in 40% text colour: a 1.6-point round stroke in a 14-point box, pointing down, turned to
/// point right while folded.
final class ChevronView: NSView {
    /// Degrees; animatable through `animator()`.
    @objc dynamic var angle: CGFloat = 0 {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }

    override static func defaultAnimation(forKey key: NSAnimatablePropertyKey) -> Any? {
        key == "angle" ? CABasicAnimation() : super.defaultAnimation(forKey: key)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func draw(_ dirtyRect: NSRect) {
        let scale = 14.0 / 16
        let path = NSBezierPath()
        path.move(to: NSPoint(x: -4, y: -1.5))
        path.line(to: NSPoint(x: 0, y: 2.5))
        path.line(to: NSPoint(x: 4, y: -1.5))
        var transform = AffineTransform(translationByX: bounds.midX, byY: bounds.midY)
        transform.scale(scale)
        transform.rotate(byDegrees: angle)
        path.transform(using: transform)
        path.lineWidth = 1.6 * scale
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        NSColor.labelColor.withAlphaComponent(0.4).setStroke()
        path.stroke()
    }
}

extension NotesEditor.Coordinator {
    /// Folded headings' keys per note id, so a fold survives switching notes and relaunching.
    static let collapsedHeadingsKey = "notes-collapsed-headings"

    static func collapsedHeadings(_ defaults: UserDefaults = .standard) -> [String: [String]] {
        defaults.dictionary(forKey: collapsedHeadingsKey) as? [String: [String]] ?? [:]
    }

    func saveFolds(_ folded: Set<String>) {
        guard let noteId else { return }
        Self.saveFolds(folded, of: noteId)
    }

    /// An empty set drops the note's entry, as after a permanent delete.
    static func saveFolds(_ folded: Set<String>, of noteId: String, defaults: UserDefaults = .standard) {
        var all = collapsedHeadings(defaults)
        all[noteId] = folded.isEmpty ? nil : folded.sorted()
        defaults.set(all, forKey: collapsedHeadingsKey)
    }
}
