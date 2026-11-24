import AppKit

/// A borderless button that lights under the pointer as the footer buttons do: a `selection5` fill with round ends and
/// a `textPrimary` glyph, both in one frame.
final class HoverButton: NSButton {
    private var restingTint: NSColor?
    private var isHovered = false {
        didSet {
            guard isHovered != oldValue else { return }
            if isHovered { restingTint = contentTintColor }
            contentTintColor = isHovered ? Tokens.textPrimary : restingTint
            needsDisplay = true
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        // Without its own layer, a favorite's app icon drew from a different image rep.
        wantsLayer = true
        // Helm's panels never activate Helm, so the area has to track while another app is active.
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A borderless button pads its frame about 3 points above and below its alignment rect, which the size
    /// constraints set. The fill takes the alignment rect, so a square button gets a circle, while the padded frame
    /// keeps its click area and glyph where they were.
    override func draw(_ dirtyRect: NSRect) {
        if isHovered {
            let fill = convert(alignmentRect(forFrame: frame), from: superview)
            let radius = min(fill.width, fill.height) / 2
            Tokens.selection5.setFill()
            NSBezierPath(roundedRect: fill, xRadius: radius, yRadius: radius).fill()
        }
        super.draw(dirtyRect)
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    /// A button hidden, or a window hidden, under the pointer gets no exit event, so either clears the hover.
    override func viewDidHide() {
        super.viewDidHide()
        isHovered = false
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        guard let window else { return }
        NotificationCenter.default.addObserver(
            self, selector: #selector(occlusionChanged), name: NSWindow.didChangeOcclusionStateNotification,
            object: window
        )
    }

    @objc private func occlusionChanged() {
        if window?.occlusionState.contains(.visible) != true { isHovered = false }
    }
}
