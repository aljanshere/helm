import AppKit

/// A borderless button that lights under the pointer as the footer buttons do: a `selection5` fill with round ends and
/// a `textPrimary` glyph, both in one frame, and `selection10` while it is held.
final class HoverButton: NSButton {
    /// The cell highlights while the mouse is down inside, as the button tracks it.
    private final class Cell: NSButtonCell {
        override func highlight(_ flag: Bool, withFrame cellFrame: NSRect, in controlView: NSView) {
            super.highlight(flag, withFrame: cellFrame, in: controlView)
            (controlView as? HoverButton)?.updateFill()
        }
    }

    private var restingTint: NSColor?
    var isHovered = false {
        didSet {
            guard isHovered != oldValue else { return }
            super.contentTintColor = isHovered ? Tokens.textPrimary : restingTint
            updateFill()
        }
    }

    /// The tint a caller sets is the resting one, also when a toggle sets it under the pointer.
    override var contentTintColor: NSColor? {
        get { super.contentTintColor }
        set {
            restingTint = newValue
            super.contentTintColor = isHovered ? Tokens.textPrimary : newValue
        }
    }

    /// The glyph draws in a subview, so a sublayer at the back sits under it.
    private let fill = CALayer()

    override init(frame: NSRect) {
        super.init(frame: frame)
        cell = Cell()
        isBordered = false
        wantsLayer = true
        layer?.insertSublayer(fill, at: 0)
        addTrackingArea(tracking)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Helm's panels never activate Helm, so the area has to track while another app is active.
    private lazy var tracking = NSTrackingArea(
        rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
    )

    /// Off for a button whose list sets `isHovered`, as the results list does for the section gear.
    var tracksPointer = true {
        didSet {
            guard tracksPointer != oldValue else { return }
            if tracksPointer { addTrackingArea(tracking) } else { removeTrackingArea(tracking) }
        }
    }

    /// A borderless button pads its frame about 3 points above and below its alignment rect, which the size
    /// constraints set. The fill takes the alignment rect, so a square button gets a circle, while the padded frame
    /// keeps its click area and glyph where they were.
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.frame = convert(alignmentRect(forFrame: frame), from: superview)
        fill.cornerRadius = min(fill.frame.width, fill.frame.height) / 2
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateFill()
    }

    private func updateFill() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            fill.backgroundColor = isHighlighted ? Tokens.selection10.cgColor
                : isHovered ? Tokens.selection5.cgColor : nil
        }
        CATransaction.commit()
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    /// The press tracks the mouse until its release and swallows the exit event, so a release outside clears the
    /// hover here.
    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        guard let window, !bounds.contains(convert(window.mouseLocationOutsideOfEventStream, from: nil)) else { return }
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
