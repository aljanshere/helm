import AppKit
import HelmCore
import NotesUI

extension NSToolbarItem.Identifier {
    static let aiNewChat = Self("helm.ai.newChat")
    static let aiActions = Self("helm.ai.actions")
    static let aiChatSettings = Self("helm.ai.chatSettings")
}

extension AIChatWindowController: NSToolbarDelegate {
    func makeContent() {
        sidebar.onSelect = { [unowned self] chat in select(chat) }
        sidebar.onAction = { [unowned self] action, chat in run(action, on: chat) }
        sidebar.actions = { [unowned self] chat in actionSections(for: chat) }
        windowPane.onPlus = { [unowned self] in openActionPanel() }
        chatSettings.onClose = { [unowned self] in toggleChatSettings(nil) }
        chatSettings.onModel = { [unowned self] in showModelPicker() }
        modelPicker.onPick = { [unowned self] choice in pick(choice) }
        modelPicker.onClose = { [unowned self] in chatSettings.showPickerOpen(false) }
        chatSettings.onFolder = { [unowned self] path in setFolder(path) }
        chatSettings.onInstructions = { [unowned self] text in setInstructions(text) }
        windowPane.input.delegate = self

        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = 220
        sidebarItem.maximumThickness = 320
        let chatItem = NSSplitViewItem(viewController: windowPane)
        chatItem.minimumThickness = Self.chatMinWidth
        let inspector = NSSplitViewItem(inspectorWithViewController: chatSettings)
        inspector.minimumThickness = Self.chatSettingsWidth
        inspector.maximumThickness = Self.chatSettingsWidth
        split.onToggleSidebar = { [unowned self] in setPane(.sidebar, shown: !panes.showsSidebar) }
        let layout = settings.value(.aiChatLayout)
        sidebarItem.isCollapsed = !layout.showsSidebar
        inspector.isCollapsed = !layout.showsChatSettings
        // The split takes the sidebar's width from its frame; moving the divider after the first layout costs a second
        // layout pass as the window opens.
        sidebar.view.frame.size.width = Self.sidebarWidth
        split.splitViewItems = [sidebarItem, chatItem, inspector]
        // Behind-window blending replaces what draws under it in the window (the sidebar and inspector materials, the
        // window background), so each pane shows the launcher panel's surface. Every pane draws nearly solid over it,
        // the side panes a step lighter than the chat.
        for pane in [sidebar, windowPane, chatSettings] {
            let fill = ChatPaneFill(pane === windowPane ? Tokens.chatPaneFill : Tokens.chatSidePaneFill)
            let surface = ThemeSurface(cornerRadius: 0, content: fill)
            surface.frame = pane.view.bounds
            surface.autoresizingMask = [.width, .height]
            pane.view.addSubview(surface, positioned: .below, relativeTo: nil)
        }
        addPaneEdges()
        // The title bar takes its style and the toolbar before the content: set after it, they rework the content's
        // title bar area and add about 3 ms to each open in helm-vm.
        window?.toolbarStyle = .unified
        // The chat draws its own title; the window keeps its title for the Window menu and Accessibility.
        window?.titleVisibility = .hidden
        let toolbar = NSToolbar(identifier: "helm.ai")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window?.toolbar = toolbar
        window?.contentViewController = split
        layoutObservers = [sidebarItem, inspector].map { item in
            item.observe(\.isCollapsed) { [unowned self] _, _ in
                saveLayout()
                placeHeader()
            }
        }
        (window as? AIChatWindow)?.focusOrder = sidebar.keyViews + [windowPane.input] + chatSettings.keyViews
        addTitles()
    }

    /// A 1-point `separator` edge where each side pane meets the chat.
    private func addPaneEdges() {
        for (pane, onTrailing) in [(sidebar.view, true), (chatSettings.view, false)] {
            let line = NSBox()
            line.boxType = .custom
            line.borderWidth = 0
            line.fillColor = Tokens.separator
            line.translatesAutoresizingMaskIntoConstraints = false
            pane.addSubview(line)
            NSLayoutConstraint.activate([
                onTrailing ? line.trailingAnchor.constraint(equalTo: pane.trailingAnchor)
                    : line.leadingAnchor.constraint(equalTo: pane.leadingAnchor),
                line.topAnchor.constraint(equalTo: pane.topAnchor),
                line.bottomAnchor.constraint(equalTo: pane.bottomAnchor),
                line.widthAnchor.constraint(equalToConstant: 1)
            ])
        }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .flexibleSpace, .aiNewChat, .sidebarTrackingSeparator, .flexibleSpace, .aiActions,
         .aiChatSettings, .inspectorTrackingSeparator]
    }

    /// The chat's title on one line (13 points, `textSecondary`), centered on the toolbar's buttons over the chat. A
    /// toolbar item would draw it on glass. The model shows in Chat Settings.
    private func addTitles() {
        let title = NSTextField(labelWithString: ChatThread.untitled)
        title.font = Tokens.inter(size: 13, weight: 400)
        title.textColor = Tokens.textSecondary
        title.lineBreakMode = .byTruncatingTail
        // A title that held its width would make the chat wider than `chatMinWidth`, and a pane that opens in a narrow
        // window would then widen the window.
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        title.setAccessibilityIdentifier("helm.ai.windowTitle")
        windowPane.onChatShown = { name, _ in title.stringValue = name }
        windowPane.onChatShown(window?.title ?? ChatThread.untitled, modelTitle)
        title.translatesAutoresizingMaskIntoConstraints = false
        let pane = windowPane.view
        pane.addSubview(title)
        titlesLeading = title.leadingAnchor.constraint(equalTo: pane.leadingAnchor)
        placeHeader()
        NSLayoutConstraint.activate([
            titlesLeading,
            // Clear of the ⌘ and sliders buttons on the right.
            title.trailingAnchor.constraint(lessThanOrEqualTo: pane.trailingAnchor, constant: -100),
            title.centerYAnchor.constraint(equalTo: pane.safeAreaLayoutGuide.topAnchor, constant: -26)
        ])
    }

    /// With the sidebar hidden, the window buttons, the sidebar button, and New Chat sit over the chat, so the title
    /// starts after them. While Chat Settings shows, its close button stands in for the sliders button.
    func placeHeader() {
        let sidebarShows = split.splitViewItems.first?.isCollapsed == false
        // shortcut: the measured width of those buttons on macOS 27, not read from the toolbar; re-measure if it moves.
        titlesLeading.constant = Tokens.headerPadding + (sidebarShows ? 0 : 176)
        let settingsShows = split.splitViewItems.last?.isCollapsed == false
        window?.toolbar?.items.first { $0.itemIdentifier == .aiChatSettings }?.isHidden = settingsShows
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        let buttons: [NSToolbarItem.Identifier: (symbol: String, label: String)] = [
            .aiNewChat: ("square.and.pencil", "New Chat"), .aiActions: ("command", "Actions"),
            .aiChatSettings: ("slider.horizontal.3", "Chat Settings")
        ]
        let actions: [NSToolbarItem.Identifier: Selector] = [
            .aiNewChat: #selector(newChat(_:)), .aiActions: #selector(openActionPanel),
            .aiChatSettings: #selector(toggleChatSettings(_:))
        ]
        guard let (symbol, label) = buttons[identifier], let action = actions[identifier] else { return nil }
        let item = NSToolbarItem(itemIdentifier: identifier)
        // 16-point wide glyphs, as on the target's toolbar.
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)?
            .withSymbolConfiguration(.init(pointSize: 12, weight: .regular))
        item.label = label
        item.toolTip = label
        item.isBordered = true
        item.target = self
        item.action = action
        return item
    }
}

/// A pane's fill over its panel surface, redrawn with the current appearance's color. Over the Dark glass it lets the
/// glass show through, as the other windows show it.
private final class ChatPaneFill: NSView {
    private static let darkGlassAlpha: CGFloat = 0.6

    private let color: NSColor

    init(_ color: NSColor) {
        self.color = color
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let fill = GlassSurface.glass == .dark ? color.withAlphaComponent(Self.darkGlassAlpha) : color
        layer?.backgroundColor = fill.cgColor
    }
}
