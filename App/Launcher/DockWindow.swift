import AppKit
import HelmCore
import NotesUI

/// The row of root items under the launcher, then the editor button (docs/spec.md, Dock). A child window of the
/// launcher that never takes key, so typing stays in the search field.
final class DockWindow: NSPanel {
    static let height: CGFloat = 126
    private static let pillHeight: CGFloat = 72
    private static let padding: CGFloat = 9

    var onRun: (RootItem) -> Void = { _ in }
    var onEdit: () -> Void = {}
    private let row = NSStackView()
    private var ids: [ItemID]?

    init() {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        // The verify driver tells this level-8 child from the launcher by its title.
        title = "Dock"
        row.orientation = .horizontal
        row.alignment = .bottom
        row.spacing = 8
        row.setAccessibilityIdentifier("helm.dock")
        // A sibling under the buttons rather than their container, so a magnified button can rise past its edge.
        let pill = PanelSurface(cornerRadius: 20, content: NSView())
        let container = NSView()
        for view in [pill, row] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(view)
        }
        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            row.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -Self.padding),
            pill.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: -Self.padding),
            pill.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: Self.padding),
            pill.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            pill.heightAnchor.constraint(equalToConstant: Self.pillHeight)
        ])
        contentView = container
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Rebuilds the buttons only when the items changed, so showing the launcher does no work here.
    func show(_ items: [RootItem]) {
        guard items.map(\.id) != ids else { return }
        ids = items.map(\.id)
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for item in items {
            let button = DockButton(title: item.title, tinted: !Self.isPicture(item.icon)) { [unowned self] in
                onRun(item)
            }
            button.image = Self.image(of: item.icon) { [weak button] in button?.image = $0 }
            row.addArrangedSubview(button)
        }
        let edit = DockButton(title: "Edit Dock", tinted: true) { [unowned self] in onEdit() }
        edit.image = NSImage(systemSymbolName: "square.grid.2x2", accessibilityDescription: nil)
        row.addArrangedSubview(edit)
    }

    func clearHover() {
        row.arrangedSubviews.forEach { ($0 as? DockButton)?.clearHover() }
    }

    /// App and window icons draw in their own colors; a tile shows only its symbol, as a glyph.
    private static func isPicture(_ icon: HelmCore.IconRef) -> Bool {
        switch icon {
        case .file, .window, .swatch, .thumbnail: true
        case .symbol, .tile: false
        }
    }

    /// A file icon that is not cached yet comes later through `loaded`.
    private static func image(of icon: HelmCore.IconRef, loaded: @escaping @MainActor (NSImage) -> Void) -> NSImage? {
        switch icon {
        case .file(let url): IconCache.shared.icon(for: url, loaded: loaded)
        case .symbol(let name): NSImage(systemSymbolName: name, accessibilityDescription: nil)
        // A tile's filled symbol reads as a blob without its tile, so the dock draws its outline variant.
        case .tile(let name, _):
            NSImage(systemSymbolName: name.replacingOccurrences(of: ".fill", with: ""), accessibilityDescription: nil)
                ?? NSImage(systemSymbolName: name, accessibilityDescription: nil)
        case .window(let command): WindowIcon.image(command)
        case .swatch(let color): ContentIcon.swatch(color)
        case .thumbnail(let url): ContentIcon.thumbnail(url, loaded: loaded)
        }
    }
}

/// A rounded square that grows under the pointer and names its item in the shared tooltip.
private final class DockButton: NSView {
    private static let size: CGFloat = 54
    private static let magnifiedSize: CGFloat = 67
    private static let duration: TimeInterval = 0.15

    var image: NSImage? {
        get { imageView.image }
        set { imageView.image = newValue }
    }

    private let onClick: () -> Void
    private let tooltip: FooterTooltip
    private let tinted: Bool
    private let imageView = NSImageView()
    private var sizeConstraints: [NSLayoutConstraint] = []
    private var isHovered = false

    init(title: String, tinted: Bool, onClick: @escaping () -> Void) {
        self.onClick = onClick
        self.tinted = tinted
        tooltip = FooterTooltip(title: title, lift: 10)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.contentTintColor = tinted ? Tokens.textSecondary : nil
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)
        translatesAutoresizingMaskIntoConstraints = false
        // App icons carry a margin, so they take half the button and glyphs a third.
        let share: CGFloat = tinted ? 1 / 3 : 1 / 2
        sizeConstraints = [widthAnchor.constraint(equalToConstant: Self.size),
                           heightAnchor.constraint(equalToConstant: Self.size)]
        NSLayoutConstraint.activate(sizeConstraints + [
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            imageView.widthAnchor.constraint(equalTo: widthAnchor, multiplier: share),
            imageView.heightAnchor.constraint(equalTo: heightAnchor, multiplier: share)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
        setAccessibilityIdentifier("helm.dock.item")
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (isHovered ? Tokens.controlFill : Tokens.selection5).cgColor
            layer?.borderColor = (isHovered ? Tokens.focusRing : Tokens.separator).cgColor
        }
    }

    /// A button removed under the pointer gets no exit event, and its tooltip is a child of the dock window, so it
    /// would stay on screen with the dock.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { clearHover() }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func accessibilityPerformPress() -> Bool {
        onClick()
        return true
    }

    override func mouseEntered(with event: NSEvent) {
        setHovered(true, animated: true)
        tooltip.show(over: self)
    }

    override func mouseExited(with event: NSEvent) {
        clearHover(animated: true)
    }

    override func mouseDown(with event: NSEvent) {
        tooltip.hide()
    }

    override func mouseUp(with event: NSEvent) {
        guard bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        onClick()
    }

    func clearHover(animated: Bool = false) {
        tooltip.hide()
        setHovered(false, animated: animated)
    }

    /// Grows from the bottom edge, which the row's bottom alignment keeps still.
    private func setHovered(_ hovered: Bool, animated: Bool) {
        guard hovered != isHovered else { return }
        isHovered = hovered
        needsDisplay = true
        if tinted { imageView.contentTintColor = hovered ? Tokens.textPrimary : Tokens.textSecondary }
        let side = hovered ? Self.magnifiedSize : Self.size
        let moves = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        NSAnimationContext.runAnimationGroup { context in
            context.duration = moves ? Self.duration : 0
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            context.allowsImplicitAnimation = true
            sizeConstraints.forEach { $0.animator().constant = side }
            window?.contentView?.layoutSubtreeIfNeeded()
        } completionHandler: { [weak self] in
            self?.window?.invalidateShadow()
        }
    }
}
