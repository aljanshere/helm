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
            updateFill()
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        wantsLayer = true
        // Helm's panels never activate Helm, so the area has to track while another app is active.
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A borderless button pads its alignment rect by about 3 points above and below, so a square size constraint
    /// gave a frame taller than wide and the fill an upright pill. With none, the fill is the circle or pill the
    /// constraints give.
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }

    override func layout() {
        super.layout()
        layer?.cornerRadius = bounds.height / 2
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFill()
    }

    private func updateFill() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = isHovered ? Tokens.selection5.cgColor : nil
        }
        CATransaction.commit()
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
