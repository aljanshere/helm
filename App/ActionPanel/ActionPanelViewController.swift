import AppKit
import HelmCore
import NotesUI

final class ActionPanelViewController: NSViewController, NSTextFieldDelegate {
    private static let fieldHeight: CGFloat = 40
    private static let fieldPadding: CGFloat = 16
    private static let rowHeight: CGFloat = 36
    private static let rowRadius: CGFloat = 8
    private static let separatorHeight: CGFloat = 17
    private static let sectionHeight: CGFloat = 24

    var onRun: (Action) -> Void = { _ in }
    var onClose: () -> Void = {}

    private let field = InputField()
    private let list = NSStackView()
    private let scroll = OverlayScrollView()
    private let hairline = NSBox()
    private var stack: [[ActionSection]] = []
    private var rows: [ActionRowView] = []
    private var selection = 0
    /// The one row under the pointer, as in the root list: rows never track the pointer themselves.
    private var hoveredRow: Int? {
        didSet {
            for (index, row) in rows.enumerated() { row.isHovered = index == hoveredRow }
        }
    }
    private var editor: NSView?

    override func loadView() {
        let surface = NSView()
        surface.setAccessibilityElement(true)
        surface.setAccessibilityRole(.group)
        surface.setAccessibilityIdentifier("helm.actionPanel")
        configureField()
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 0
        list.edgeInsets = NSEdgeInsets(
            top: Tokens.listPadding, left: Tokens.listPadding, bottom: Tokens.listPadding, right: Tokens.listPadding
        )
        let document = FlippedView()
        list.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(list)
        document.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = document
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        trackPointer()

        hairline.boxType = .custom
        hairline.borderWidth = 0
        hairline.fillColor = Tokens.separator

        for subview in [scroll, hairline, field] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            surface.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: surface.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: hairline.topAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            list.topAnchor.constraint(equalTo: document.topAnchor),
            list.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            list.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            hairline.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 1),
            hairline.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Self.fieldHeight),
            field.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: Self.fieldPadding),
            field.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -Self.fieldPadding),
            field.centerYAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Self.fieldHeight / 2)
        ])
        view = PanelSurface(cornerRadius: ActionPanelWindow.cornerRadius, content: surface, popover: true)
    }

    private func trackPointer() {
        // The list stops at its ends instead of bouncing past them.
        scroll.verticalScrollElasticity = .none
        scroll.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(contentScrolled), name: NSView.boundsDidChangeNotification,
            object: scroll.contentView
        )
    }

    private func configureField() {
        let font = Tokens.inter(size: 13, weight: 400)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.font = font
        field.textColor = Tokens.textPrimary
        field.delegate = self
        field.setAccessibilityIdentifier("helm.actionPanel.search")
        setPlaceholder("Search for actions…")
    }

    private func setPlaceholder(_ text: String) {
        field.placeholderAttributedString = NSAttributedString(string: text, attributes: [
            .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textPlaceholder, .kern: 0.1
        ])
    }

    func show(_ sections: [ActionSection]) -> CGFloat {
        closeEditor()
        stack = [sections]
        setPlaceholder("Search for actions…")
        field.stringValue = ""
        view.window?.makeFirstResponder(field)
        return render(sections)
    }

    func showEditor(_ editor: NSView, height: CGFloat) {
        closeEditor()
        self.editor = editor
        for subview in [scroll, hairline, field] as [NSView] { subview.isHidden = true }
        editor.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(editor)
        NSLayoutConstraint.activate([
            editor.topAnchor.constraint(equalTo: view.topAnchor),
            editor.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            editor.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            editor.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        resize(to: height)
    }

    var isEditing: Bool { editor != nil }

    func closeEditor() {
        guard let editor else { return }
        editor.removeFromSuperview()
        self.editor = nil
        for subview in [scroll, hairline, field] as [NSView] { subview.isHidden = false }
        view.window?.makeFirstResponder(field)
        refilter()
    }

    func controlTextDidChange(_ notification: Notification) {
        refilter()
    }

    private func refilter() {
        resize(to: render(ActionFilter.filter(stack.last ?? [], by: field.stringValue)))
    }

    private func resize(to height: CGFloat) {
        guard let window = view.window else { return }
        window.setFrame(NSRect(origin: window.frame.origin, size: NSSize(width: window.frame.width, height: height)),
                        display: true)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        if selector == #selector(cancelOperation(_:)) {
            if !field.stringValue.isEmpty {
                field.stringValue = ""
                refilter()
            } else if stack.count > 1 {
                stack.removeLast()
                setPlaceholder(stack.count > 1 ? "Search…" : "Search for actions…")
                refilter()
            } else {
                onClose()
            }
            return true
        }
        switch SearchHeader.shortcut(in: textView, for: selector) {
        case .previousRow: moveSelection(by: -1)
        case .nextRow: moveSelection(by: 1)
        case .primaryAction: if rows.indices.contains(selection) { run(rows[selection].action) }
        default: return false
        }
        return true
    }

    private func run(_ action: Action) {
        guard case .submenu(let sections) = action.kind else {
            onRun(action)
            return
        }
        stack.append(sections)
        field.stringValue = ""
        setPlaceholder("Search…")
        refilter()
    }

    private func render(_ visible: [ActionSection]) -> CGFloat {
        list.arrangedSubviews.forEach { $0.removeFromSuperview() }
        hoveredRow = nil
        rows = []
        var height = Tokens.listPadding * 2
        // One row's icon indents every title, so the titles stay in one column.
        let hasIcons = visible.contains { section in
            section.actions.contains { $0.icon != nil || ActionIcons.symbol(for: $0.id) != nil }
        }
        for (index, section) in visible.enumerated() {
            if let title = section.title {
                add(SectionTitle(title), height: Self.sectionHeight)
                height += Self.sectionHeight
            } else if index > 0 {
                add(Separator(), height: Self.separatorHeight)
                height += Self.separatorHeight
            }
            for action in section.actions {
                let row = ActionRowView(action, hasIconColumn: hasIcons)
                let rowIndex = rows.count
                row.onClick = { [unowned self] in
                    select(rowIndex)
                    run(action)
                }
                rows.append(row)
                add(row, height: Self.rowHeight)
                height += Self.rowHeight
            }
        }
        select(0)
        return min(height + 1 + Self.fieldHeight, ActionPanelWindow.maximumHeight)
    }

    private func add(_ subview: NSView, height: CGFloat) {
        list.addArrangedSubview(subview)
        NSLayoutConstraint.activate([
            subview.heightAnchor.constraint(equalToConstant: height),
            subview.widthAnchor.constraint(equalTo: list.widthAnchor, constant: -Tokens.listPadding * 2)
        ])
    }

    /// An arrow press while the selection is scrolled out of view starts from the hovered or a visible row, as in the
    /// root list, instead of scrolling back to the selection first.
    private func moveSelection(by offset: Int) {
        guard rows.indices.contains(selection) else { return }
        let hovered = hoveredRow
        // The key takes over from the pointer, so the hover goes before the selection scrolls under a still pointer.
        hoveredRow = nil
        let shown = scroll.documentVisibleRect
        let frame = { (row: Int) in self.rows[row].convert(self.rows[row].bounds, to: self.scroll.documentView) }
        let start = ListSelection.arrowStart(
            selectionShows: shown.intersects(frame(selection)),
            visible: rows.indices.filter { ListSelection.showsFully(frame($0), in: shown) }, hovered: hovered,
            down: offset > 0
        )
        select(start ?? selection + offset)
    }

    override func mouseMoved(with event: NSEvent) { updateHover() }

    override func mouseEntered(with event: NSEvent) { updateHover() }

    override func mouseExited(with event: NSEvent) { hoveredRow = nil }

    /// Wheel and momentum scrolls move the rows under a still pointer, so the hover follows them.
    @objc private func contentScrolled() {
        if hoveredRow != nil || NSApp.currentEvent?.type == .scrollWheel { updateHover() }
    }

    private func updateHover() {
        guard let window = view.window, let document = scroll.documentView else { return }
        let location = window.mouseLocationOutsideOfEventStream
        guard let hit = window.contentView?.hitTest(location), hit.isDescendant(of: list) else {
            hoveredRow = nil
            return
        }
        let point = document.convert(location, from: nil)
        hoveredRow = rows.firstIndex { $0.convert($0.bounds, to: document).contains(point) }
    }

    private func select(_ index: Int) {
        guard !rows.isEmpty else { return }
        selection = min(max(index, 0), rows.count - 1)
        for (rowIndex, row) in rows.enumerated() { row.isSelected = rowIndex == selection }
        list.layoutSubtreeIfNeeded()
        rows[selection].scrollToVisible(rows[selection].bounds)
    }
}

private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// AppKit switches a scroll view to legacy scrollers while a mouse is attached, and a legacy scroller takes a column
/// from the rows. The rows keep the panel's full width.
private final class OverlayScrollView: NSScrollView {
    override var scrollerStyle: NSScroller.Style {
        get { .overlay }
        set { _ = newValue }
    }
}

private final class SectionTitle: NSView {
    init(_ text: String) {
        super.init(frame: .zero)
        let label = NSTextField(
            labelWithAttributedString: NSAttributedString(string: text, attributes: Tokens.sectionText)
        )
        label.setAccessibilityIdentifier("helm.actionPanel.section")
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

private final class Separator: NSView {
    init() {
        super.init(frame: .zero)
        let line = NSBox()
        line.boxType = .custom
        line.borderWidth = 0
        line.fillColor = Tokens.separator
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.centerYAnchor.constraint(equalTo: centerYAnchor),
            line.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
