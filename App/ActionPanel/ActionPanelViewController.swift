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
        case .previousRow: select(selection - 1)
        case .nextRow: select(selection + 1)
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

private final class ActionRowView: NSView {
    private static let iconSize: CGFloat = 16
    private static let iconGap: CGFloat = 8

    let action: Action
    var onClick: () -> Void = {}
    private var symbolLayer: CALayer?

    init(_ action: Action, hasIconColumn: Bool) {
        self.action = action
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        let title = NSTextField(
            labelWithAttributedString: NSAttributedString(
                string: action.title, attributes: action.style == .destructive ? Tokens.errorText : Tokens.bodyText
            )
        )
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let keys = NSStackView(views: action.shortcut.map(Keycap.caps(for:)) ?? [])
        keys.spacing = 2
        for subview in [title, keys] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            addSubview(subview)
        }
        let titleInset = Tokens.rowPadding + (hasIconColumn ? Self.iconSize + Self.iconGap : 0)
        switch action.icon {
        case .some(.symbol(let name)): addSymbol(name)
        case .some(let icon): addIcon(icon)
        case nil: if let name = ActionIcons.symbol(for: action.id) { addSymbol(name) }
        }
        NSLayoutConstraint.activate([
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: titleInset),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            keys.leadingAnchor.constraint(greaterThanOrEqualTo: title.trailingAnchor, constant: Tokens.rowIconGap),
            keys.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.rowPadding),
            keys.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.row)
        setAccessibilityLabel(action.title)
        setAccessibilityIdentifier("helm.actionPanel.row")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The action's own icon, such as the app a paste goes to.
    private func addIcon(_ icon: HelmCore.IconRef) {
        let view = NSImageView(image: Self.image(for: icon))
        view.imageScaling = .scaleProportionallyUpOrDown
        // The row's label already names the app.
        view.cell?.setAccessibilityElement(false)
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.rowPadding),
            view.centerYAnchor.constraint(equalTo: centerYAnchor),
            view.widthAnchor.constraint(equalToConstant: Self.iconSize),
            view.heightAnchor.constraint(equalToConstant: Self.iconSize)
        ])
    }

    /// A symbol in the title's color, drawn as a masked layer: an image view per row made each ⌘K open about 4 ms
    /// slower (PR #32).
    private func addSymbol(_ name: String) {
        guard let image = ActionIcons.bitmap(for: name) else { return }
        let mask = CALayer()
        mask.contents = image
        mask.contentsGravity = .center
        mask.contentsScale = ActionIcons.bitmapScale
        let icon = CALayer()
        icon.mask = mask
        layer?.addSublayer(icon)
        symbolLayer = icon
    }

    override func layout() {
        super.layout()
        let box = CGRect(
            x: Tokens.rowPadding, y: (bounds.height - Self.iconSize) / 2, width: Self.iconSize, height: Self.iconSize
        )
        symbolLayer?.frame = box
        symbolLayer?.mask?.frame = CGRect(origin: .zero, size: box.size)
    }

    private static func image(for icon: HelmCore.IconRef) -> NSImage {
        switch icon {
        case .file(let url): NSWorkspace.shared.icon(forFile: url.path)
        case .symbol(let name): NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage()
        case .tile(let symbol, let group): TileIcon.image(symbol: symbol, group: group)
        }
    }

    var isSelected = false {
        didSet {
            setAccessibilitySelected(isSelected)
            needsDisplay = true
        }
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = isSelected ? Tokens.selection10.cgColor : nil
        symbolLayer?.backgroundColor = (action.style == .destructive ? Tokens.red : Tokens.textPrimary).cgColor
    }

    override func mouseDown(with event: NSEvent) {
        onClick()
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
