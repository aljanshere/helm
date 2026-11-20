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
    private let icon = SymbolImageView()
    private let title = NSTextField(labelWithString: "")
    private let chevron = SymbolImageView()
    private let popover = PickerWindow()

    init(identifier: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Tokens.fieldRadius
        layer?.cornerCurve = .continuous
        icon.contentTintColor = Tokens.textSecondary
        chevron.contentTintColor = Tokens.textSecondary
        chevron.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 10, weight: .semibold)
        let stack = NSStackView(views: [icon, title, chevron])
        stack.spacing = 6
        stack.setCustomSpacing(8, after: title)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 32),
            icon.widthAnchor.constraint(equalToConstant: 14),
            icon.heightAnchor.constraint(equalToConstant: 14),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.popUpButton)
        setAccessibilityIdentifier(identifier)
        popover.onClose = { [weak self] in self?.showOpen(false) }
        showOpen(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var isOpen: Bool { popover.isVisible }

    func toggle() {
        guard !isOpen else { return popover.close(returningKey: true) }
        guard window != nil else { return }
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

    override func mouseDown(with event: NSEvent) {
        if takesKeyboardFocus { window?.makeFirstResponder(self) }
        toggle()
    }

    override func accessibilityPerformPress() -> Bool {
        toggle()
        return true
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        showOpen(isOpen)
    }

    private func showSelection() {
        let option = options.first { $0.value == selected }
        title.attributedStringValue = NSAttributedString(string: option?.title ?? "", attributes: Tokens.bodyText)
        icon.image = option?.icon.flatMap(PickerWindow.image)
        icon.isHidden = icon.image == nil
        setAccessibilityLabel(option?.title)
    }

    private func showOpen(_ open: Bool) {
        chevron.image = NSImage(systemSymbolName: open ? "chevron.up" : "chevron.down", accessibilityDescription: nil)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (open ? Tokens.selection5 : .clear).cgColor
        }
    }
}

/// The open dropdown: a search field over the options, grouped apart. It takes key while it shows, so typing filters;
/// ↑↓ move the highlight, ↵ or a click picks, Esc clears the search and then closes, and a click elsewhere closes.
@MainActor
final class PickerWindow: NSPanel, NSTextFieldDelegate {
    static let width: CGFloat = 188
    static let maximumHeight: CGFloat = 280
    private static let fieldHeight: CGFloat = 40
    private static let rowHeight: CGFloat = 36
    private static let inset: CGFloat = 8
    private static let groupGap: CGFloat = 17
    private static let surface = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0x36 / 255, green: 0x34 / 255, blue: 0x34 / 255, alpha: 1)
            : NSColor(srgbRed: 0xFA / 255, green: 0xFA / 255, blue: 0xFA / 255, alpha: 1)
    }

    var onClose: () -> Void = {}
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
        contentView = makeContent()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// The launcher reads a resign to a showing picker as a resign to its own child window.
    static func isShown(over parent: NSWindow) -> Bool {
        parent.childWindows?.contains { $0 is PickerWindow && $0.isVisible } == true
    }

    static func image(for icon: HelmCore.IconRef) -> NSImage? {
        switch icon {
        case .symbol(let name):
            NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .regular))
        case .file(let url): NSWorkspace.shared.icon(forFile: url.path)
        case .tile(let symbol, let group): TileIcon.image(symbol: symbol, group: group)
        case .swatch(let color): ContentIcon.swatch(color)
        case .thumbnail(let url): NSImage(contentsOf: url)
        }
    }

    private func makeContent() -> NSView {
        let content = NSView()
        content.wantsLayer = true
        content.layer?.cornerRadius = 12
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
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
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
            hairline.topAnchor.constraint(equalTo: content.topAnchor, constant: Self.fieldHeight - 1),
            hairline.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 1),
            scroll.topAnchor.constraint(equalTo: content.topAnchor, constant: Self.fieldHeight),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            noResults.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            noResults.centerYAnchor.constraint(equalTo: scroll.centerYAnchor)
        ])
        return content
    }

    func show(_ model: PickerModel<String>, below anchor: NSView, onPick: @escaping (String) -> Void) {
        guard let parent = anchor.window else { return }
        self.model = model
        self.onPick = onPick
        field.stringValue = ""
        let anchorFrame = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let height = reload()
        setFrame(NSRect(
            x: anchorFrame.minX - 2, y: anchorFrame.minY - 9 - height, width: Self.width, height: height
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
            if index > 0, option.group != model.shown[index - 1].group { top += Self.groupGap }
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
        if let content = contentView {
            content.effectiveAppearance.performAsCurrentDrawingAppearance {
                content.layer?.backgroundColor = Self.surface.cgColor
                content.layer?.borderColor = Tokens.border.cgColor
            }
        }
        return min(Self.fieldHeight + listHeight, Self.maximumHeight)
    }

    private func showHighlight() {
        for case let (index, row as PickerRow) in rows.subviews.enumerated() {
            row.isHighlighted = index == model.highlighted
        }
        if let index = model.highlighted { rows.scrollToVisible(rowFrames[index].insetBy(dx: 0, dy: -Self.inset)) }
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
private final class PickerRow: NSView {
    private let onClick: () -> Void

    var isHighlighted = false {
        didSet {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                layer?.backgroundColor = (isHighlighted ? Tokens.selection10 : .clear).cgColor
            }
            setAccessibilitySelected(isHighlighted)
        }
    }

    init(_ option: PickerOption<String>, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Tokens.fieldRadius
        layer?.cornerCurve = .continuous
        let title = NSTextField(labelWithAttributedString: NSAttributedString(
            string: option.title, attributes: Tokens.bodyText
        ))
        let icon = SymbolImageView()
        icon.image = option.icon.flatMap(PickerWindow.image)
        icon.contentTintColor = Tokens.textPrimary
        icon.imageScaling = .scaleProportionallyDown
        for view in [icon, title] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.centerXAnchor.constraint(equalTo: leadingAnchor, constant: 17),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(lessThanOrEqualToConstant: 16),
            icon.heightAnchor.constraint(lessThanOrEqualToConstant: 16),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 33),
            title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
            title.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.menuItem)
        setAccessibilityLabel(option.title)
        setAccessibilityIdentifier("helm.picker.row")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func mouseDown(with event: NSEvent) {
        onClick()
    }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }
}
