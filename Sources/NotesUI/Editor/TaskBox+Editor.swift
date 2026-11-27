import AppKit
import NotesCore

/// The task tick box under the pointer, which shows the hover fill and owns the one tooltip rect over it. Only the
/// hovered box gets a tooltip rect, so a note with many tasks adds no tracking per line.
final class TaskBoxHover: NSObject, NSViewToolTipOwner {
    struct Box: Equatable {
        /// The gutter a click toggles, in view coordinates.
        var gutter: NSRect
        var checked: Bool
    }

    var box: Box?
    var tip: NSView.ToolTipTag?

    /// Names what a click does, in the tooltip and to VoiceOver.
    static func help(checked: Bool) -> String {
        checked ? "Mark as Not Done" : "Mark as Done"
    }

    func view(
        _ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?
    ) -> String { box.map { Self.help(checked: $0.checked) } ?? "" }
}

/// A task's tick box as a VoiceOver check box; a press toggles it like a click.
final class TaskBoxElement: NSAccessibilityElement {
    private let press: @MainActor (NSPoint) -> Bool
    private var center = NSPoint.zero

    init(editor: NotesTextView) {
        press = { [weak editor] point in editor?.toggleTask(at: point) ?? false }
        super.init()
        setAccessibilityParent(editor)
        setAccessibilityRole(.checkBox)
    }

    /// Puts this element on the box at `gutter` (view coordinates) of `editor`, in that box's state.
    func place(gutter: NSRect, checked: Bool, in editor: NSView) {
        center = NSPoint(x: gutter.midX, y: gutter.midY)
        setAccessibilityValue(checked ? 1 : 0)
        setAccessibilityHelp(TaskBoxHover.help(checked: checked))
        setAccessibilityFrame(NSAccessibility.screenRect(fromView: editor, rect: gutter))
    }

    override func accessibilityPerformPress() -> Bool {
        let (press, center) = (press, center)
        return MainActor.assumeIsolated { press(center) }
    }
}

extension NotesTextView {
    /// The task whose gutter contains `point` (view coordinates): its fragment and that gutter in view coordinates.
    func taskBox(at point: NSPoint) -> (fragment: BlockLayoutFragment, gutter: NSRect)? {
        let origin = textContainerOrigin
        guard let fragment = textLayoutManager?.textLayoutFragment(
            for: CGPoint(x: point.x - origin.x, y: point.y - origin.y)
        ) as? BlockLayoutFragment, case .task = fragment.block
        else { return nil }
        let gutter = gutter(of: fragment)
        return gutter.contains(point) ? (fragment, gutter) : nil
    }

    private func gutter(of fragment: BlockLayoutFragment) -> NSRect {
        let frame = fragment.layoutFragmentFrame
        let origin = textContainerOrigin
        return fragment.gutterRect.offsetBy(dx: origin.x + frame.minX, dy: origin.y + frame.minY)
    }

    /// Toggles the task whose gutter contains `point` (view coordinates) as one undoable edit; false if none does.
    func toggleTask(at point: NSPoint) -> Bool {
        // After an edit, fragments not yet re-laid out sit at estimated positions, so the hit would land on the wrong
        // paragraph; lay out what is on screen first.
        textLayoutManager?.textViewportLayoutController.layoutViewport()
        guard let textStorage, let content = textContentStorage, let fragment = taskBox(at: point)?.fragment,
              case let .task(indent, checked) = fragment.block
        else { return false }
        let start = content.offset(from: content.documentRange.location, to: fragment.rangeInElement.location)
        let paragraph = (string as NSString).paragraphRange(for: NSRange(location: start, length: 0))
        guard shouldChangeText(in: paragraph, replacementString: nil) else { return true }
        textStorage.addAttribute(.noteBlock, value: BlockAttr.task(indent: indent, checked: !checked), range: paragraph)
        didChangeText()
        textLayoutManager?.textViewportLayoutController.layoutViewport()
        updateTaskHover(at: point)
        return true
    }

    /// Lights the tick box under `point` (view coordinates), or none for nil, and moves the tooltip rect onto it.
    func updateTaskHover(at point: NSPoint?) {
        var box: TaskBoxHover.Box?
        if let point, let found = taskBox(at: point), case let .task(_, checked) = found.fragment.block {
            box = TaskBoxHover.Box(gutter: found.gutter, checked: checked)
        }
        guard box != taskHover.box else { return }
        if let old = taskHover.box { setNeedsDisplay(hoverFill(old.gutter)) }
        if let tip = taskHover.tip { removeToolTip(tip) }
        taskHover.tip = nil
        taskHover.box = box
        guard let box else { return }
        setNeedsDisplay(hoverFill(box.gutter))
        taskHover.tip = addToolTip(box.gutter, owner: taskHover, userData: nil)
    }

    /// The hover fill of the Notes buttons, a rounded square 3 points out from the tick box, under the text.
    func drawTaskHover() {
        guard let box = taskHover.box else { return }
        let rect = hoverFill(box.gutter)
        let radius = 7 * CGFloat(zoom)
        NSColor(Theme.hover).setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }

    private func hoverFill(_ gutter: NSRect) -> NSRect {
        let scale = CGFloat(zoom)
        return BlockLayoutFragment.markerCell(in: gutter, scale: scale).insetBy(dx: -3 * scale, dy: -3 * scale)
    }

    /// One check box element per task in the laid-out viewport, placed only when an accessibility client asks. The
    /// view keeps them, because a client reads an element's attributes after it read the list.
    func taskBoxElements() -> [TaskBoxElement] {
        guard let textLayoutManager, let viewport = textLayoutManager.textViewportLayoutController.viewportRange
        else { return [] }
        var boxes: [(gutter: NSRect, checked: Bool)] = []
        textLayoutManager.enumerateTextLayoutFragments(from: viewport.location) { fragment in
            guard fragment.rangeInElement.location.compare(viewport.endLocation) == .orderedAscending else {
                return false
            }
            if let fragment = fragment as? BlockLayoutFragment, case let .task(_, checked) = fragment.block {
                boxes.append((gutter(of: fragment), checked))
            }
            return true
        }
        taskBoxes = Array(taskBoxes.prefix(boxes.count))
        taskBoxes += (taskBoxes.count..<boxes.count).map { _ in TaskBoxElement(editor: self) }
        for (element, box) in zip(taskBoxes, boxes) {
            element.place(gutter: box.gutter, checked: box.checked, in: self)
        }
        return taskBoxes
    }
}
