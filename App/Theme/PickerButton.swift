import AppKit
import HelmCore

/// Helm's one dropdown: a trigger that shows the current choice and opens `PickerWindow` under itself.
@MainActor
final class PickerButton: NSView {
    var options: [PickerOption<String>] = [] {
        didSet { showSelection() }
    }
    var selected = "" {
        didSet { showSelection() }
    }
    var onPick: (String) -> Void = { _ in }
    var iconConfiguration: NSImage.SymbolConfiguration? {
        didSet { showSelection() }
    }
    private let icon = SymbolImageView()
    private let title = NSTextField(labelWithString: "")
    private let chevron = SymbolImageView()
    /// Made on first open, so a screen with a dropdown opens without building a window.
    private var popover: PickerWindow?

    /// In a form the trigger fills its field: the title in `textPrimary`, a small chevron at the field's right edge,
    /// and no fill of its own while open.
    private let fillsField: Bool

    init(identifier: String, fillsField: Bool = false) {
        self.fillsField = fillsField
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        icon.contentTintColor = Tokens.textSecondary
        chevron.contentTintColor = Tokens.textSecondary
        // Measured on the target trigger: the icon's glyph 13 from the left, the text 9.5 after it, a 10 by 6 chevron
        // glyph 12 after the text and 11 from the right, so "All Types" makes it 125 wide [V helm-vm2]. The symbol
        // images pad their glyphs, so the gaps here are between images.
        let stack = NSStackView(views: [icon, title])
        stack.addView(chevron, in: fillsField ? .trailing : .leading)
        stack.spacing = 6
        stack.setCustomSpacing(8, after: title)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        // The header's search field gives way to the trigger, never the other way round.
        for view in [icon, title, chevron] {
            view.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        // A field has a fixed width, so a long title there, such as in a half-width field, ends in an ellipsis.
        title.lineBreakMode = .byTruncatingTail
        if fillsField { title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal) }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 32),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: fillsField ? 0 : 11),
            // The chevron image pads its glyph, so in a field it reaches past the edge to end the glyph 14 from it.
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: fillsField ? 2.5 : -9),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.popUpButton)
        setAccessibilityIdentifier(identifier)
        showOpen(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var isOpen: Bool { popover?.isOpen == true }

    func toggle() {
        if let popover, popover.isOpen { return popover.close(returningKey: true) }
        guard window != nil else { return }
        let popover = popover ?? PickerWindow()
        popover.onClose = { [weak self] in self?.showOpen(false) }
        self.popover = popover
        popover.show(PickerModel(options: options, selected: selected), below: self) { [weak self] value in
            guard let self else { return }
            selected = value
            onPick(value)
        }
        showOpen(true)
    }

    /// A form's dropdown takes Tab focus; the header filter leaves focus in the search field.
    var takesKeyboardFocus = false

    override var acceptsFirstResponder: Bool { takesKeyboardFocus }
    override var canBecomeKeyView: Bool { takesKeyboardFocus }

    /// Space, ↵, and ↓ open it, as they open a pop-up button.
    override func keyDown(with event: NSEvent) {
        guard [49, 36, 76, 125].contains(event.keyCode), event.modifierFlags.isDisjoint(with: [.command, .control])
        else { return super.keyDown(with: event) }
        toggle()
    }

    /// The title label would take the click otherwise.
    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        if takesKeyboardFocus { window?.makeFirstResponder(self) }
        toggle()
    }

    override func accessibilityPerformPress() -> Bool {
        toggle()
        return true
    }

    /// A screen that goes away takes its open picker with it, so the picker never floats over the next screen.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        popover?.close(returningKey: false)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        showOpen(isOpen)
    }

    private func showSelection() {
        let option = options.first { $0.value == selected }
        title.attributedStringValue = NSAttributedString(
            string: option?.title ?? "", attributes: fillsField ? Tokens.bodyText : Tokens.secondaryText
        )
        let image = option?.icon.flatMap(PickerWindow.image)
        icon.image = iconConfiguration.flatMap { image?.withSymbolConfiguration($0) } ?? image
        icon.isHidden = icon.image == nil
        setAccessibilityLabel(option?.title)
    }

    /// The pointer over the trigger gives it a `selection10` fill, as on the target's dropdowns [V helm-vm2]. A trigger
    /// that fills its field has no fill of its own, so it hands the hover to the field's box.
    private var isHovered = false {
        didSet {
            showOpen(isOpen)
            onHover(isHovered)
        }
    }
    var onHover: (Bool) -> Void = { _ in }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    private func showOpen(_ open: Bool) {
        chevron.image = NSImage(systemSymbolName: open ? "chevron.up" : "chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: fillsField ? 7 : 12, weight: .bold))
        let fill = fillsField ? NSColor.clear : isHovered ? Tokens.selection10 : open ? Tokens.selection5 : .clear
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = fill.cgColor
        }
    }
}
