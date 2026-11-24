import AppKit

/// The field look on every screen but forms: a `selection5` fill, a 1-point `border` edge, and radius 8. While the
/// focus is inside it, the edge becomes the 2-point `focusRing`, so no field shows the system accent ring.
final class FieldBox: NSView {
    struct Style {
        let fill: NSColor
        let border: NSColor
        let focusRing: NSColor
        /// With this color, focus keeps the edge 1 point wide in `focusRing` and adds 1 point outside the box, so the
        /// 2-point ring sits half outside, as a form's does on the target.
        let outerRing: NSColor?
        let padding: CGFloat
        /// How far a one-line field's text sits above the box's center, and a text area above its top inset.
        var lineRaise: CGFloat = 0

        static let standard = Style(
            fill: Tokens.selection5, border: Tokens.border, focusRing: Tokens.focusRing, outerRing: nil,
            padding: Tokens.fieldPadding
        )
        static let form = Style(
            fill: Tokens.formFieldFill, border: Tokens.formFieldBorder, focusRing: Tokens.formFocusRing,
            outerRing: Tokens.focusRing, padding: Tokens.formFieldPadding
        )
        static let formColumns = Style(
            fill: form.fill, border: form.border, focusRing: form.focusRing, outerRing: form.outerRing,
            padding: Tokens.formColumnFieldPadding, lineRaise: Tokens.formColumnLineRaise
        )
        /// The Model dropdown in Chat Settings: the standard fill under a form's edge and half-outside ring.
        static let dropdown = Style(
            fill: Tokens.selection5, border: Tokens.formFieldBorder, focusRing: Tokens.formFocusRing,
            outerRing: Tokens.focusRing, padding: Tokens.fieldPadding
        )
    }

    private let style: Style
    private let outerRingLayer = CALayer()
    private var focusObservation: NSKeyValueObservation?
    private var isFocused = false {
        didSet { if isFocused != oldValue { needsDisplay = true } }
    }
    /// A form field's edge and ring turn red while its value has an error.
    var showsError = false {
        didSet { if showsError != oldValue { needsDisplay = true } }
    }
    /// Shows the ring without focus, as a dropdown's box does while its picker is open.
    var showsRing = false {
        didSet { if showsRing != oldValue { needsDisplay = true } }
    }
    /// A `selection10` fill, as a dropdown's box shows under the pointer, the fill a header dropdown takes.
    var showsHover = false {
        didSet { if showsHover != oldValue { needsDisplay = true } }
    }

    /// With a height, `content` is one line centered in the box; without one, it fills the box, as a text area does.
    /// Search fields and the AI Chat input bar pass a radius of half their height, so they draw as pills.
    init(
        _ content: NSView, height: CGFloat? = Tokens.fieldHeight, radius: CGFloat = Tokens.fieldRadius,
        style: Style = .standard
    ) {
        self.style = style
        let padding = style.padding
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        if style.outerRing != nil {
            outerRingLayer.borderWidth = 1
            outerRingLayer.cornerCurve = .continuous
            outerRingLayer.isHidden = true
            layer?.addSublayer(outerRingLayer)
        }
        translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        (content as? NSControl)?.focusRingType = .none
        addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding)
        ])
        if let height {
            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: height),
                content.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -style.lineRaise)
            ])
        } else {
            let inset = Tokens.focusRingWidth
            NSLayoutConstraint.activate([
                content.topAnchor.constraint(equalTo: topAnchor, constant: inset - style.lineRaise),
                content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset - style.lineRaise)
            ])
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = (showsHover ? Tokens.selection10 : style.fill).cgColor
        let ringShows = isFocused || showsRing
        layer?.borderColor = switch (ringShows, showsError) {
        case (true, true): Tokens.formErrorRing.cgColor
        case (false, true): Tokens.formErrorEdge.cgColor
        case (true, false): style.focusRing.cgColor
        case (false, false): style.border.cgColor
        }
        guard let outerRing = style.outerRing else {
            layer?.borderWidth = ringShows ? Tokens.focusRingWidth : 1
            return
        }
        layer?.masksToBounds = false
        // A layer AppKit does not own fades on change; the ring switches in one frame, as the edge does.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outerRingLayer.isHidden = !ringShows
        outerRingLayer.borderColor = (showsError ? Tokens.formErrorRing : outerRing).cgColor
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        guard let layer, style.outerRing != nil else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        outerRingLayer.frame = layer.bounds.insetBy(dx: -1, dy: -1)
        outerRingLayer.cornerRadius = layer.cornerRadius + 1
    }

    /// A text field edits through the window's field editor, which AppKit places inside the field while it edits.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        focusObservation = window?.observe(\.firstResponder, options: [.initial, .new]) { [weak self] window, _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.isFocused = (window.firstResponder as? NSView)?.isDescendant(of: self) == true
            }
        }
    }
}
