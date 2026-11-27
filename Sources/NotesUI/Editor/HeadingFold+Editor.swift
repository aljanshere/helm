import AppKit
import NotesCore

/// The editor's folded headings, keyed by paragraph start offset.
struct EditorFolds {
    /// Persisted keys (`HeadingFold.keys`) of the folded headings.
    var folded: Set<String> = []
    /// Every heading's key by its paragraph start.
    var keys: [Int: String] = [:]
    /// Each paragraph's start, heading level and heading text (nil for any other block), and the text's length, from
    /// the last scan.
    var starts: [Int] = []
    var levels: [Int?] = []
    var titles: [String?] = []
    var length = 0
    /// The text changed and `updateFolds` has not read it yet, so `starts` are stale.
    var isEditing = false
    /// Paragraph starts the folds hide; TextKit skips these paragraphs.
    var hidden: Set<Int> = []
    /// The heading under the pointer, whose chevron shows.
    var hovered: Int?
    /// Each shown heading's chevron, by key so an edit above it keeps the same view.
    var views: [String: ChevronView] = [:]

    var foldedStarts: [Int] {
        keys.filter { folded.contains($0.value) }.map(\.key)
    }

    /// Every paragraph `ranges` touch, from the one holding each range's start to the one holding its last character.
    func paragraphs(of ranges: [NSRange]) -> IndexSet {
        ranges.reduce(into: IndexSet()) { touched, range in
            guard let first = starts.lastIndex(where: { $0 <= range.location }) else { return }
            let last = starts.lastIndex { $0 <= max(range.location, NSMaxRange(range) - 1) } ?? first
            touched.insert(integersIn: first...last)
        }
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

    /// A heading's chevron shows while the pointer is on the heading's line; a task's tick box lights under it.
    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        updatePointerHover(event.locationInWindow)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        updatePointerHover(nil)
    }

    /// A scroll moves the text under a still pointer, which sends no move. Text scrolled into view still sits at
    /// estimated positions until the viewport lays out, so it lays out first.
    @objc func clipViewDidScroll() {
        if pointerInWindow != nil { textLayoutManager?.textViewportLayoutController.layoutViewport() }
        updatePointerHover(pointerInWindow)
    }

    /// Lights what is under `pointer` (window coordinates; nil once it left the editor) and keeps it for a scroll.
    func updatePointerHover(_ pointer: NSPoint?) {
        pointerInWindow = pointer
        let point = pointer.map { convert($0, from: nil) }
        updateTaskHover(at: point)
        let hovered = point.flatMap(heading(atY:))
        guard hovered != folds.hovered else { return }
        folds.hovered = hovered
        animateChevrons()
    }

    /// The text view lists only its text, so the chevrons and tick boxes join its children for their names.
    override func accessibilityChildren() -> [Any]? {
        (super.accessibilityChildren() ?? []) + Array(folds.views.values) + taskBoxElements()
    }

    /// Re-reads the headings after a load or an edit and re-lays out the text when what is hidden changed. After an
    /// edit only the paragraphs around `edited` are read again, because this runs on every keystroke. A fold that
    /// would hide any paragraph the selection or one of `revealing` touches opens, so no edit lands in text that does
    /// not show.
    func updateFolds(edited: NSRange? = nil, revealing: [NSRange] = []) {
        let string = string as NSString
        var span = NSRange(location: 0, length: string.length)
        var replaced = 0..<folds.starts.count
        // Paragraphs from here on hold the same text as before the edit, only shifted.
        var unchanged: Int?
        if let edited, !folds.starts.isEmpty, NSMaxRange(edited) <= string.length {
            unchanged = NSMaxRange(edited)
            // The span reaches into the paragraph after the edit, so its end is a paragraph boundary before the edit
            // too, shifted by the change in length.
            span = string.paragraphRange(
                for: NSRange(location: edited.location, length: min(edited.length + 1, string.length - edited.location))
            )
            let oldEnd = NSMaxRange(span) - (string.length - folds.length)
            let first = folds.starts.firstIndex { $0 >= span.location } ?? folds.starts.count
            replaced = first..<(folds.starts[first...].firstIndex { $0 >= oldEnd } ?? folds.starts.count)
        }
        let (oldKeys, oldLength, oldFolded) = (folds.keys, folds.length, folds.folded)
        readParagraphs(in: span, replacing: replaced)
        folds.isEditing = false
        let (starts, levels) = (folds.starts, folds.levels)
        let headings = levels.indices.filter { levels[$0] != nil }
        let keys = HeadingFold.keys(titles: folds.titles.compactMap { $0 })
        folds.keys = Dictionary(uniqueKeysWithValues: zip(headings.map { starts[$0] }, keys))
        if !folds.folded.isEmpty {
            // A heading after the edit keeps its fold when the edit changes how many earlier headings share its text,
            // so a pasted copy of a folded heading does not take the original's key. That includes a heading the
            // edit ends right before, whose paragraph is read again with the edit's.
            let delta = folds.length - oldLength
            let after = unchanged.flatMap { end in starts[replaced.lowerBound...].firstIndex { $0 >= end } }
                ?? starts.count
            let renamed = (after..<starts.count).compactMap { index in
                guard levels[index] != nil, let new = folds.keys[starts[index]],
                      let old = oldKeys[starts[index] - delta], old != new
                else { return nil as (old: String, new: String)? }
                return (old, new)
            }
            let carried = renamed.filter { folds.folded.contains($0.old) }.map(\.new)
            folds.folded.subtract(renamed.flatMap { [$0.old, $0.new] })
            folds.folded.formUnion(carried)
        }
        var folded = Set(headings.filter { folds.folded.contains(folds.keys[starts[$0]] ?? "") })
        var hiddenIndices = HeadingFold.hidden(levels: levels, folded: folded)
        let touched = hiddenIndices.isEmpty ? [] : folds.paragraphs(of: selectedRanges.map(\.rangeValue) + revealing)
        while let index = hiddenIndices.intersection(touched).first {
            let opened = HeadingFold.hiding(index, levels: levels, folded: folded)
            folded.subtract(opened)
            folds.folded.subtract(opened.compactMap { folds.keys[starts[$0]] })
            hiddenIndices = HeadingFold.hidden(levels: levels, folded: folded)
        }
        if folds.folded != oldFolded { onFoldChange(folds.folded) }
        let hidden = Set(hiddenIndices.map { starts[$0] })
        if hidden != folds.hidden {
            folds.hidden = hidden
            invalidateAllFragments()
        }
        // After `hidden`: a heading that now starts where a hidden paragraph did still shows its chevron.
        animateChevrons()
    }

    /// Reads the start, heading level and heading text of each paragraph in `range` (on paragraph boundaries) in place
    /// of the paragraphs at `replaced`, and shifts the starts after them by the change in length.
    private func readParagraphs(in range: NSRange, replacing replaced: Range<Int>) {
        guard let textStorage else { return }
        let string = string as NSString
        var starts: [Int] = []
        var levels: [Int?] = []
        var titles: [String?] = []
        // One attribute lookup per run of equal blocks, not per paragraph.
        var block: BlockAttr?
        var blockRange = NSRange(location: 0, length: 0)
        string.enumerateSubstrings(in: range, options: [.byParagraphs, .substringNotRequired]) { _, paragraph, _, _ in
            if paragraph.location >= NSMaxRange(blockRange) {
                block = textStorage.attribute(
                    .noteBlock, at: paragraph.location, longestEffectiveRange: &blockRange, in: range
                ) as? BlockAttr
            }
            let level: Int? = if case let .heading(level) = block { level } else { nil }
            starts.append(paragraph.location)
            levels.append(level)
            titles.append(level == nil ? nil : string.substring(with: paragraph))
        }
        folds.starts.replaceSubrange(replaced, with: starts)
        folds.levels.replaceSubrange(replaced, with: levels)
        folds.titles.replaceSubrange(replaced, with: titles)
        let delta = string.length - folds.length
        for index in (replaced.lowerBound + starts.count)..<folds.starts.count { folds.starts[index] += delta }
        folds.length = string.length
    }

    /// Folds or opens the heading at `start` and reports the new folded set.
    func toggleFold(at start: Int) {
        guard let key = folds.keys[start] else { return }
        if folds.folded.remove(key) == nil {
            folds.folded.insert(key)
            // A caret or selection in the section moves to the heading's end instead of opening the fold again.
            if let heading = folds.starts.firstIndex(of: start),
               !HeadingFold.hidden(levels: folds.levels, folded: [heading])
                   .isDisjoint(with: folds.paragraphs(of: selectedRanges.map(\.rangeValue))) {
                setSelectedRange(NSRange(location: contentEnd(of: start), length: 0))
            }
        }
        updateFolds()
        animateChevrons()
        onFoldChange(folds.folded)
    }

    /// Another note's folds: its chevrons start fresh.
    func resetFolds(_ folded: Set<String>) {
        for view in folds.views.values {
            if let tip = view.tip { removeToolTip(tip) }
            view.removeFromSuperview()
        }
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

    /// Keeps one chevron view per shown heading in the laid-out viewport, beside its first line; runs after every
    /// layout pass (from `draw`), so headings off screen cost nothing.
    func positionChevrons() {
        guard let textLayoutManager, let content = textLayoutManager.textContentManager,
              let viewport = textLayoutManager.textViewportLayoutController.viewportRange
        else { return }
        let document = content.documentRange.location
        let visible = content.offset(from: document, to: viewport.location)
            ..< content.offset(from: document, to: viewport.endLocation)
        let shown = Dictionary(
            folds.keys.filter { visible.contains($0.key) && !folds.hidden.contains($0.key) }.map { ($0.value, $0.key) }
        ) { first, _ in first }
        for (key, view) in folds.views where shown[key] == nil {
            if let tip = view.tip { removeToolTip(tip) }
            view.removeFromSuperview()
            folds.views[key] = nil
        }
        for (key, start) in shown {
            guard let rect = chevronRect(for: start) else { continue }
            let view = folds.views[key] ?? ChevronView()
            if view.superview == nil {
                view.alphaValue = chevronStarts.contains(start) ? 1 : 0
                view.isFolded = folds.folded.contains(key)
                view.angle = view.isFolded ? -90 : 0
                addSubview(view)
                folds.views[key] = view
            }
            guard view.frame != rect else { continue }
            view.frame = rect
            if let tip = view.tip { removeToolTip(tip) }
            view.tip = addToolTip(rect, owner: view, userData: nil)
        }
    }

    /// Measured: the chevron fades in 0.14 s (ease) and turns in 0.2 s on the chrome ease curve; under Reduce Motion
    /// it shows, hides and turns at once.
    func animateChevrons() {
        let shown = chevronStarts
        let isReduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        for (start, key) in folds.keys {
            guard let view = folds.views[key] else { continue }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = isReduced ? 0 : 0.14
                context.timingFunction = CAMediaTimingFunction(name: .default)
                view.animator().alphaValue = shown.contains(start) ? 1 : 0
            }
            view.isFolded = folds.folded.contains(key)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = isReduced ? 0 : 0.2
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.23, 1, 0.32, 1)
                view.animator().angle = view.isFolded ? -90 : 0
            }
        }
    }
}

/// A heading's fold chevron in 40% text colour: a 1.6-point round stroke in a 14-point box, pointing down, turned to
/// point right while folded.
final class ChevronView: NSView, NSViewToolTipOwner {
    /// Degrees; animatable through `animator()`.
    @objc dynamic var angle: CGFloat = 0 {
        didSet { needsDisplay = true }
    }

    var isFolded = false
    /// The editor's tooltip rect over this chevron, since the editor takes every click and pointer move.
    var tip: NSView.ToolTipTag?

    /// Names what a click does, in the tooltip and to VoiceOver.
    var help: String { isFolded ? "Unfold Heading" : "Fold Heading" }

    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?
    ) -> String { help }

    override var isFlipped: Bool { true }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .image }
    override func accessibilityHelp() -> String? { help }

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
