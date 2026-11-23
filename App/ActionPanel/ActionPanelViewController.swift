import AppKit
import HelmCore
import NotesUI

final class ActionPanelViewController: NSViewController, NSTextFieldDelegate {
    private static let fieldPadding: CGFloat = 16
    private static let rowHeight: CGFloat = 36
    private static let rowRadius: CGFloat = 8
    private static let separatorHeight: CGFloat = 17
    private static let sectionHeight: CGFloat = 24

    let style: Style
    var onRun: (Action) -> Void = { _ in }
    var onClose: () -> Void = {}

    private let field = InputField()
    private let list = NSStackView()
    private let scroll = OverlayScrollView()
    private let hairline = NSBox()
    /// One level of sections, with the search text, submenu row, and scroll it had when a submenu opened from it.
    private struct Level {
        let sections: [ActionSection]
        var query = ""
        var openedRow: String?
        var scrollOrigin = NSPoint.zero
    }

    private var stack: [Level] = []
    private var rows: [ActionRowView] = []
    private var pendingViews: (() -> Void)?
    private var selection = 0
    private var editor: NSView?

    init(style: Style) {
        self.style = style
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func loadView() {
        let surface = NSView()
        surface.setAccessibilityElement(true)
        surface.setAccessibilityRole(.group)
        surface.setAccessibilityIdentifier("helm.actionPanel")
        configureField()
        list.orientation = .vertical
        // Centered, so a group line can span the panel while the rows keep their inset.
        list.alignment = .centerX
        list.spacing = 0
        list.edgeInsets = NSEdgeInsets(top: Tokens.listPadding, left: 0, bottom: Tokens.listPadding, right: 0)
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
        NSLayoutConstraint.activate(placementConstraints(in: surface) + [
            scroll.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            list.topAnchor.constraint(equalTo: document.topAnchor),
            list.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            list.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            list.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            hairline.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            hairline.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            hairline.heightAnchor.constraint(equalToConstant: 1),
            field.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: style.fieldPadding),
            field.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -style.fieldPadding)
        ])
        view = makeSurface(around: surface)
    }

    private func trackPointer() {
        // The list stops at its ends instead of bouncing past them.
        scroll.verticalScrollElasticity = .none
        scroll.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self
        ))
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
        stack = [Level(sections: sections)]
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
        resize(to: render(ActionFilter.filter(stack.last?.sections ?? [], by: field.stringValue)))
    }

    private func resize(to height: CGFloat) {
        guard let window = view.window else { return }
        var frame = window.frame
        if style == .aiChat { frame.origin.y = frame.maxY - height }
        frame.size.height = height
        window.setFrame(frame, display: true)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        if selector == #selector(cancelOperation(_:)) {
            if !field.stringValue.isEmpty {
                field.stringValue = ""
                refilter()
            } else if stack.count > 1 {
                stack.removeLast()
                let level = stack[stack.count - 1]
                setPlaceholder(stack.count > 1 ? "Search…" : "Search for actions…")
                field.stringValue = level.query
                refilter()
                addPendingViews()
                scroll.contentView.scroll(to: level.scrollOrigin)
                if let row = rows.firstIndex(where: { $0.action.id == level.openedRow }) { select(row) }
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

    func run(_ action: Action) {
        guard case .submenu(let sections) = action.kind else {
            onRun(action)
            return
        }
        stack[stack.count - 1].query = field.stringValue
        stack[stack.count - 1].openedRow = action.id
        stack[stack.count - 1].scrollOrigin = scroll.contentView.bounds.origin
        stack.append(Level(sections: sections))
        field.stringValue = ""
        setPlaceholder("Search…")
        refilter()
    }
}

extension ActionPanelViewController {
    /// Builds the views that fit the panel now and the rest on the next turn of the run loop: building every row of
    /// an app's 17 actions at once made each ⌘K open about 15 ms slower.
    private func render(_ visible: [ActionSection]) -> CGFloat {
        list.arrangedSubviews.forEach { $0.removeFromSuperview() }
        rows = []
        // One row's icon indents every title, so the titles stay in one column.
        let hasIcons = visible.contains { section in
            section.actions.contains { $0.icon != nil || ActionIcons.symbol(for: $0.id) != nil }
        }
        let views = listViews(for: visible, hasIcons: hasIcons)
        var height = Tokens.listPadding * 2
        var firstCount = 0
        for view in views {
            if height < style.maximumHeight { firstCount += 1 }
            height += view.height
        }
        views.prefix(firstCount).forEach { add($0.make(), height: $0.height, inset: $0.inset) }
        pendingViews = { [unowned self] in
            views.dropFirst(firstCount).forEach { add($0.make(), height: $0.height, inset: $0.inset) }
        }
        DispatchQueue.main.async { [weak self] in self?.addPendingViews() }
        scroll.contentView.scroll(to: .zero)
        select(0)
        return min(height + 1 + style.fieldHeight, style.maximumHeight)
    }

    /// A later render can run first and leave its own views pending; adding them early is harmless.
    private func addPendingViews() {
        let pending = pendingViews
        pendingViews = nil
        pending?()
    }

    /// Each header, separator, and row of the list, with its height and inset; a row joins `rows` once it is made.
    private func listViews(
        for visible: [ActionSection], hasIcons: Bool
    ) -> [(height: CGFloat, inset: CGFloat, make: () -> NSView)] {
        visible.enumerated().flatMap { index, section in
            let top: [(height: CGFloat, inset: CGFloat, make: () -> NSView)] = if let title = section.title {
                [(Self.sectionHeight, Tokens.listPadding, { SectionTitle(title) })]
            } else if index > 0, style == .launcher {
                [(Self.separatorHeight, Tokens.listPadding, { Separator() })]
            } else if index > 0 {
                // AI Chat's group line spans the panel and fades out toward its edges.
                [(Self.separatorHeight, 0, { FadedSeparator() })]
            } else {
                []
            }
            return top + section.actions.map { action in
                (Self.rowHeight, Tokens.listPadding, { [unowned self] in
                    let row = ActionRowView(action, hasIconColumn: hasIcons, metrics: style.rowMetrics)
                    let rowIndex = rows.count
                    row.onClick = { [unowned self] in
                        select(rowIndex)
                        run(action)
                    }
                    rows.append(row)
                    return row
                })
            }
        }
    }

    private func add(_ subview: NSView, height: CGFloat, inset: CGFloat = Tokens.listPadding) {
        list.addArrangedSubview(subview)
        NSLayoutConstraint.activate([
            subview.heightAnchor.constraint(equalToConstant: height),
            subview.widthAnchor.constraint(equalTo: list.widthAnchor, constant: -inset * 2)
        ])
    }

    /// An arrow press while a scroll has moved the selection out of view starts from a visible row, as in the root
    /// list, instead of scrolling back to the selection first.
    private func moveSelection(by offset: Int) {
        guard rows.indices.contains(selection) else { return }
        let shown = scroll.documentVisibleRect
        let frame = { (row: Int) in self.rows[row].convert(self.rows[row].bounds, to: self.scroll.documentView) }
        let start = ListSelection.arrowStart(
            selectionShows: shown.intersects(frame(selection)),
            visible: rows.indices.filter { ListSelection.showsFully(frame($0), in: shown) }, hovered: nil,
            down: offset > 0
        )
        select(start ?? selection + offset)
    }

    /// Only a real pointer move selects the row under it; rows that scroll or open under a still pointer do not.
    override func mouseMoved(with event: NSEvent) {
        guard let hit = view.window?.contentView?.hitTest(event.locationInWindow),
              let row = rows.firstIndex(where: { hit.isDescendant(of: $0) }), row != selection else { return }
        select(row, scrolling: false)
    }

    private func select(_ index: Int, scrolling: Bool = true) {
        guard !rows.isEmpty else { return }
        selection = min(max(index, 0), rows.count - 1)
        for (rowIndex, row) in rows.enumerated() { row.isSelected = rowIndex == selection }
        guard scrolling else { return }
        list.layoutSubtreeIfNeeded()
        rows[selection].scrollToVisible(rows[selection].bounds)
    }
}

extension ActionPanelViewController {
    enum Style {
        /// The launcher's: the search under the list, the panel held by its bottom edge.
        case launcher
        /// AI Chat's: the search over the list, the panel hanging from its top edge.
        case aiChat

        var maximumHeight: CGFloat {
            self == .launcher ? ActionPanelWindow.maximumHeight : ActionPanelWindow.chatMaximumHeight
        }

        var cornerRadius: CGFloat {
            self == .launcher ? ActionPanelWindow.cornerRadius : ActionPanelWindow.chatCornerRadius
        }

        var fieldHeight: CGFloat { self == .launcher ? 40 : 39 }

        /// Puts the caret 16 points in and the placeholder 18, as the target's.
        var fieldPadding: CGFloat { self == .launcher ? 16 : 17 }

        var rowMetrics: ActionRowView.Metrics { self == .launcher ? .launcher : .aiChat }
    }

    /// AI Chat's list is system glass: over the chat it reads 46 with a lit top and bottom edge, as the target's.
    private func makeSurface(around content: NSView) -> NSView {
        guard style == .aiChat else {
            return PanelSurface(cornerRadius: style.cornerRadius, content: content, popover: true, edge: .lit)
        }
        let glass = NSGlassEffectView()
        glass.cornerRadius = style.cornerRadius
        glass.contentView = content
        return glass
    }

    private func placementConstraints(in surface: NSView) -> [NSLayoutConstraint] {
        let height = style.fieldHeight
        return switch style {
        case .launcher: [
            scroll.topAnchor.constraint(equalTo: surface.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: hairline.topAnchor),
            hairline.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -height),
            field.centerYAnchor.constraint(equalTo: surface.bottomAnchor, constant: -height / 2 - Tokens.rowTextRise)
        ]
        case .aiChat: [
            field.centerYAnchor.constraint(equalTo: surface.topAnchor, constant: height / 2),
            hairline.topAnchor.constraint(equalTo: surface.topAnchor, constant: height),
            scroll.topAnchor.constraint(equalTo: hairline.bottomAnchor),
            scroll.bottomAnchor.constraint(equalTo: surface.bottomAnchor)
        ]
        }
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
