import AppKit

/// The one field look on every screen: a `selection5` fill, a 1-point `border` edge, and radius 8. While the focus is
/// inside it, the edge becomes the 2-point `focusRing`, so no field shows the system accent ring.
final class FieldBox: NSView {
    private var focusObservation: NSKeyValueObservation?
    private var isFocused = false {
        didSet { if isFocused != oldValue { needsDisplay = true } }
    }

    /// With a height, `content` is one line centered in the box; without one, it fills the box, as a text area does.
    /// Search fields and the AI Chat input bar pass a radius of half their height, so they draw as pills.
    init(_ content: NSView, height: CGFloat? = Tokens.fieldHeight, radius: CGFloat = Tokens.fieldRadius) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false
        content.translatesAutoresizingMaskIntoConstraints = false
        (content as? NSControl)?.focusRingType = .none
        addSubview(content)
        let padding = Tokens.fieldPadding
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding)
        ])
        if let height {
            NSLayoutConstraint.activate([
                heightAnchor.constraint(equalToConstant: height),
                content.centerYAnchor.constraint(equalTo: centerYAnchor)
            ])
        } else {
            NSLayoutConstraint.activate([
                content.topAnchor.constraint(equalTo: topAnchor, constant: Tokens.focusRingWidth),
                content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Tokens.focusRingWidth)
            ])
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Tokens.selection5.cgColor
        layer?.borderColor = (isFocused ? Tokens.focusRing : Tokens.border).cgColor
        layer?.borderWidth = isFocused ? Tokens.focusRingWidth : 1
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
