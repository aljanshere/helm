import AppKit
import HelmCore
import NotesUI

/// The open dropdown: a search field over the options, grouped apart. It takes key while it shows, so typing filters;
/// ↑↓ and the pointer move the highlight, ↵ or a click picks, Esc clears the search and then closes, and a click
/// elsewhere closes.
@MainActor
final class PickerWindow: NSPanel, NSTextFieldDelegate, GlassWindow {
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
    var glassContent: NSView { content }
    var glassCornerRadius: CGFloat { Self.cornerRadius }
    private let field = InputField()
    private let rows = FlippedView()
    private let scroll = NSScrollView()
    private let noResults = NSTextField(labelWithAttributedString: NSAttributedString(
        string: "No Results", attributes: Tokens.secondaryText
    ))
    private var model = PickerModel<String>(options: [], selected: nil)
    private var onPick: (String) -> Void = { _ in }
    private var rowFrames: [NSRect] = []
    private var isClosing = false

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
        makeContent()
        showGlass()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// The launcher reads a resign to a showing picker as a resign to its own child window.
    static func isShown(over parent: NSWindow) -> Bool {
        parent.childWindows?.contains { ($0 as? PickerWindow)?.isOpen == true } == true
    }

    /// A child window orders out with its parent and back in with it, so a parent that hides closes its picker first.
    static func close(over parent: NSWindow) {
        parent.childWindows?.compactMap { $0 as? PickerWindow }.forEach { $0.close(returningKey: false) }
    }

    static func image(for icon: HelmCore.IconRef) -> NSImage? {
        switch icon {
        case .symbol(let name):
            ContentIcon.outline(name) ?? NSImage(systemSymbolName: name, accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold))
        case .file(let url): NSWorkspace.shared.icon(forFile: url.path)
        case .tile(let symbol, let group): TileIcon.image(symbol: symbol, group: group)
        case .swatch(let color): ContentIcon.swatch(color)
        case .thumbnail(let url): NSImage(contentsOf: url)
        case .window(let command): WindowIcon.image(command)
        }
    }

    private func makeContent() {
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
        scroll.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self
        ))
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
    }

    func show(_ model: PickerModel<String>, below anchor: NSView, onPick: @escaping (String) -> Void) {
        guard let parent = anchor.window else { return }
        self.model = model
        self.onPick = onPick
        field.stringValue = ""
        let anchorFrame = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let height = reload()
        // 5 left of the trigger and 9 under it, as the target's edge sits [V helm-vm2]; a trigger near the screen's
        // bottom lifts it onto the screen.
        let bottom = parent.screen.map(\.visibleFrame.minY) ?? -.greatestFiniteMagnitude
        setFrame(NSRect(
            x: anchorFrame.minX - 5, y: max(bottom, anchorFrame.minY - 9 - height), width: Self.width, height: height
        ), display: false)
        isClosing = false
        ignoresMouseEvents = false
        Motion.fadeIn(self, over: Motion.dropdownIn, grows: true) {
            parent.addChildWindow(self, ordered: .above)
            orderFront(nil)
        }
        makeKey()
        makeFirstResponder(field)
        (field.currentEditor() as? NSTextView)?.insertionPointColor = Tokens.textPrimary  // not the accent color
    }

    /// Shown and not fading out.
    var isOpen: Bool { isVisible && !isClosing }

    /// Returns key to the window it opened over only when the picker closes by key or pick, not by a click elsewhere.
    func close(returningKey: Bool) {
        guard isOpen else { return }
        let parent = parent
        parent?.removeChildWindow(self)
        isClosing = true
        ignoresMouseEvents = true
        Motion.fadeOut(self, over: Motion.dropdownOut, curve: .easeIn)
        if returningKey { parent?.makeKey() }
        onClose()
    }

    override func resignKey() {
        super.resignKey()
        guard isOpen else { return }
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

    /// Only a real pointer move highlights the row under it; rows that open or scroll under a still pointer do not.
    override func mouseMoved(with event: NSEvent) {
        guard let hit = contentView?.hitTest(event.locationInWindow),
              let index = rowViews.firstIndex(where: { $0 === hit }), index != model.highlighted else { return }
        model.highlight(index)
        showHighlight(scrolling: false)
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

    private var rowViews: [PickerRow] { rows.subviews.compactMap { $0 as? PickerRow } }

    private func showHighlight(scrolling: Bool = true) {
        for (index, row) in rowViews.enumerated() { row.isHighlighted = index == model.highlighted }
        guard scrolling, let index = model.highlighted else { return }
        rows.scrollToVisible(rowFrames[index].insetBy(dx: 0, dy: -Self.inset))
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
