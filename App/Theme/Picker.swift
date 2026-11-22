import AppKit
import HelmCore
import NotesUI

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

    var isOpen: Bool { popover?.isVisible == true }

    func toggle() {
        if let popover, popover.isVisible { return popover.close(returningKey: true) }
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

    private func showOpen(_ open: Bool) {
        chevron.image = NSImage(systemSymbolName: open ? "chevron.up" : "chevron.down", accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: fillsField ? 7 : 12, weight: .bold))
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (open && !fillsField ? Tokens.selection5 : .clear).cgColor
        }
    }
}

/// The open dropdown: a search field over the options, grouped apart. It takes key while it shows, so typing filters;
/// ↑↓ move the highlight, ↵ or a click picks, Esc clears the search and then closes, and a click elsewhere closes.
@MainActor
final class PickerWindow: NSPanel, NSTextFieldDelegate {
    static let width: CGFloat = 188
    static let maximumHeight: CGFloat = 280
    private static let cornerRadius: CGFloat = 18
    private static let fieldHeight: CGFloat = 40
    private static let rowHeight: CGFloat = 36
    private static let inset: CGFloat = 8
    private static let groupGap: CGFloat = 17
    /// Over the launcher's surface material, which reads #1E1D1D and #F5F5F5 here, so the panel reads #3A3939 in dark
    /// mode and #F8F7F7 in light as the target does [V helm-vm2].
    private static let tint = NSColor(name: nil) { appearance in
        NSColor.white.withAlphaComponent(appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? 0.14 : 0.3)
    }
    /// A 1-point inner edge in dark mode only; in light mode the window's shadow draws the only edge.
    private static let edge = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor.white.withAlphaComponent(0.08) : .clear
    }

    var onClose: () -> Void = {}
    /// The tint and edge over the window's surface material, holding the field and the rows.
    private let content = NSView()
    private let field = InputField()
    private let rows = FlippedView()
    private let scroll = NSScrollView()
    private let noResults = NSTextField(labelWithAttributedString: NSAttributedString(
        string: "No Results", attributes: Tokens.secondaryText
    ))
    private var model = PickerModel<String>(options: [], selected: nil)
    private var onPick: (String) -> Void = { _ in }
    private var rowFrames: [NSRect] = []

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: Self.maximumHeight),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        isFloatingPanel = true
        level = .modalPanel
        collectionBehavior = [.transient, .ignoresCycle, .canJoinAllApplications]
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        canHide = false
        // helmctl tells the launcher panel apart from its child windows by title.
        title = "Picker"
        contentView = makeContent()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// The launcher reads a resign to a showing picker as a resign to its own child window.
    static func isShown(over parent: NSWindow) -> Bool {
        parent.childWindows?.contains { $0 is PickerWindow && $0.isVisible } == true
    }

    /// A child window orders out with its parent and back in with it, so a parent that hides closes its picker first.
    static func close(over parent: NSWindow) {
        parent.childWindows?.compactMap { $0 as? PickerWindow }.forEach { $0.close(returningKey: false) }
    }

    static func image(for icon: HelmCore.IconRef) -> NSImage? {
        switch icon {
        // A one-letter name draws that letter in the serif face, such as Text Only's "T".
        case .symbol(let name) where name.count == 1: ContentIcon.letter(name)
        case .symbol(let name):
            NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold))
        case .file(let url): NSWorkspace.shared.icon(forFile: url.path)
        case .tile(let symbol, let group): TileIcon.image(symbol: symbol, group: group)
        case .swatch(let color): ContentIcon.swatch(color)
        case .thumbnail(let url): NSImage(contentsOf: url)
        case .window(let command): WindowIcon.image(command)
        }
    }

    private func makeContent() -> NSView {
        content.wantsLayer = true
        content.layer?.cornerRadius = Self.cornerRadius
        content.layer?.cornerCurve = .continuous
        content.layer?.borderWidth = 1
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.font = Tokens.inter(size: 13, weight: 400)
        field.textColor = Tokens.textPrimary
        field.placeholderAttributedString = NSAttributedString(string: "Search…", attributes: [
            .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textPlaceholder
        ])
        field.delegate = self
        field.setAccessibilityIdentifier("helm.picker.search")
        let hairline = NSBox()
        hairline.boxType = .custom
        hairline.borderWidth = 0
        hairline.fillColor = Tokens.separator
        scroll.documentView = rows
        scroll.drawsBackground = false
        // The target shows no scroller, not even the flash an overlay scroller gives on open; the wheel still scrolls.
        scroll.hasVerticalScroller = false
        rows.setAccessibilityRole(.menu)
        rows.setAccessibilityIdentifier("helm.picker")
        for view in [field, hairline, scroll, noResults] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            field.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            field.centerYAnchor.constraint(equalTo: content.topAnchor, constant: Self.fieldHeight / 2),
            hairline.topAnchor.constraint(equalTo: content.topAnchor, constant: Self.fieldHeight - 0.5),
            hairline.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 0.5),
            scroll.topAnchor.constraint(equalTo: content.topAnchor, constant: Self.fieldHeight),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            noResults.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            noResults.centerYAnchor.constraint(equalTo: scroll.centerYAnchor)
        ])
        return PanelSurface(cornerRadius: Self.cornerRadius, content: content)
    }

    func show(_ model: PickerModel<String>, below anchor: NSView, onPick: @escaping (String) -> Void) {
        guard let parent = anchor.window else { return }
        self.model = model
        self.onPick = onPick
        field.stringValue = ""
        let anchorFrame = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let height = reload()
        // 5 left of the trigger and 9 under it, as the target's edge sits [V helm-vm2].
        setFrame(NSRect(
            x: anchorFrame.minX - 5, y: anchorFrame.minY - 9 - height, width: Self.width, height: height
        ), display: false)
        parent.addChildWindow(self, ordered: .above)
        orderFront(nil)
        makeKey()
        makeFirstResponder(field)
    }

    /// Returns key to the window it opened over only when the picker closes by key or pick, not by a click elsewhere.
    func close(returningKey: Bool) {
        guard isVisible else { return }
        let parent = parent
        parent?.removeChildWindow(self)
        orderOut(nil)
        if returningKey { parent?.makeKey() }
        onClose()
    }

    override func resignKey() {
        super.resignKey()
        guard isVisible else { return }
        let parent = parent
        close(returningKey: false)
        // The window it opened over hears the resign as from its own child, so a click on another app hides it.
        parent?.delegate?.windowDidResignKey?(Notification(name: NSWindow.didResignKeyNotification, object: self))
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard ShortcutTable.shortcut(for: KeyCombo(event: event)) == .filterDropdown else {
            return super.performKeyEquivalent(with: event)
        }
        close(returningKey: true)
        return true
    }

    func controlTextDidChange(_ notification: Notification) {
        model.setQuery(field.stringValue)
        let top = frame.maxY
        let height = reload()
        setFrame(NSRect(x: frame.minX, y: top - height, width: Self.width, height: height), display: true)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        switch selector {
        case #selector(NSResponder.moveUp(_:)): move(by: -1)
        case #selector(NSResponder.moveDown(_:)): move(by: 1)
        case #selector(NSResponder.insertNewline(_:)): pickHighlighted()
        case #selector(NSResponder.cancelOperation(_:)):
            if model.clearQuery() {
                field.stringValue = ""
                controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
            } else {
                close(returningKey: true)
            }
        default: return false
        }
        return true
    }

    private func move(by offset: Int) {
        model.move(by: offset)
        showHighlight()
    }

    private func pickHighlighted() {
        guard let value = model.highlightedValue else { return }
        close(returningKey: true)
        onPick(value)
    }

    /// Lays out the shown options and returns the window height that fits them.
    @discardableResult
    private func reload() -> CGFloat {
        rows.subviews.forEach { $0.removeFromSuperview() }
        rowFrames = []
        var top = Self.inset
        for (index, option) in model.shown.enumerated() {
            if index > 0, option.group != model.shown[index - 1].group {
                let line = NSBox()
                line.boxType = .custom
                line.borderWidth = 0
                line.fillColor = Tokens.separator
                // A half-point line as wide as the highlight, as the target draws it [V helm-vm2].
                let middle = top + (Self.groupGap / 2).rounded(.down) + 0.5
                line.frame = NSRect(x: Self.inset, y: middle, width: Self.width - 2 * Self.inset, height: 0.5)
                rows.addSubview(line)
                top += Self.groupGap
            }
            let frame = NSRect(x: Self.inset, y: top, width: Self.width - 2 * Self.inset, height: Self.rowHeight)
            let row = PickerRow(option) { [weak self] in
                guard let self else { return }
                model.highlight(index)
                pickHighlighted()
            }
            row.frame = frame
            rows.addSubview(row)
            rowFrames.append(frame)
            top += Self.rowHeight
        }
        let listHeight = model.shown.isEmpty ? Self.rowHeight + 2 * Self.inset : top + Self.inset
        rows.frame = NSRect(x: 0, y: 0, width: Self.width, height: listHeight)
        noResults.isHidden = !model.shown.isEmpty
        showHighlight()
        content.effectiveAppearance.performAsCurrentDrawingAppearance {
            content.layer?.backgroundColor = Self.tint.cgColor
            content.layer?.borderColor = Self.edge.cgColor
        }
        return min(Self.fieldHeight + listHeight, Self.maximumHeight)
    }

    private func showHighlight() {
        for (index, row) in rows.subviews.compactMap({ $0 as? PickerRow }).enumerated() {
            row.isHighlighted = index == model.highlighted
        }
        if let index = model.highlighted { rows.scrollToVisible(rowFrames[index].insetBy(dx: 0, dy: -Self.inset)) }
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
