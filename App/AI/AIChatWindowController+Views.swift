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
        // window background), so each pane shows the launcher panel's surface. The chat draws nearly solid over it.
        for pane in [sidebar, windowPane, chatSettings] {
            let surface = PanelSurface(cornerRadius: 0, content: pane === windowPane ? ChatPaneFill() : NSView())
            surface.frame = pane.view.bounds
            surface.autoresizingMask = [.width, .height]
            pane.view.addSubview(surface, positioned: .below, relativeTo: nil)
        }
        // The title bar takes its style and the toolbar before the content: set after it, they rework the content's
        // title bar area and add about 3 ms to each open in helm-vm.
        window?.toolbarStyle = .unified
        // The chat draws the title over the model as Quick AI's header does; the window keeps its title for the
        // Window menu and Accessibility.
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
                placeTitles()
            }
        }
        (window as? AIChatWindow)?.focusOrder = sidebar.keyViews + [windowPane.input] + chatSettings.keyViews
        addTitles()
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .flexibleSpace, .aiNewChat, .sidebarTrackingSeparator, .flexibleSpace, .aiActions,
         .aiChatSettings, .inspectorTrackingSeparator]
    }

    /// The chat's title (13 points) over its model (11 points, `textSecondary`), as in Quick AI's header, centered in
    /// the toolbar band over the chat and in line with the transcript's text. A toolbar item would draw them on glass.
    private func addTitles() {
        let title = NSTextField(labelWithString: ChatThread.untitled)
        title.font = Tokens.inter(size: 13, weight: 400)
        title.textColor = Tokens.textPrimary
        let model = NSTextField(labelWithString: "")
        model.font = Tokens.inter(size: 11, weight: 400)
        model.textColor = Tokens.textSecondary
        for label in [title, model] {
            label.lineBreakMode = .byTruncatingTail
            // A title that held its width would make the chat wider than `chatMinWidth`, and a pane that opens in a
            // narrow window would then widen the window.
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        title.setAccessibilityIdentifier("helm.ai.windowTitle")
        windowPane.onChatShown = { title.stringValue = $0; model.stringValue = $1 }
        windowPane.onChatShown(window?.title ?? ChatThread.untitled, modelTitle)
        let titles = NSStackView(views: [title, model])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 1
        titles.translatesAutoresizingMaskIntoConstraints = false
        let pane = windowPane.view
        pane.addSubview(titles)
        titlesLeading = titles.leadingAnchor.constraint(equalTo: pane.leadingAnchor)
        placeTitles()
        NSLayoutConstraint.activate([
            titlesLeading,
            // Clear of the ⌘ and sliders buttons on the right.
            titles.trailingAnchor.constraint(lessThanOrEqualTo: pane.trailingAnchor, constant: -100),
            titles.centerYAnchor.constraint(equalTo: pane.safeAreaLayoutGuide.topAnchor, constant: -26)
        ])
    }

    /// With the sidebar hidden, the window buttons, the sidebar button, and New Chat sit over the chat, so the titles
    /// start after them.
    func placeTitles() {
        let sidebarShows = split.splitViewItems.first?.isCollapsed == false
        // shortcut: the measured width of those buttons on macOS 27, not read from the toolbar; re-measure if it moves.
        titlesLeading.constant = Tokens.headerPadding + (sidebarShows ? 0 : 180)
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
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        item.label = label
        item.toolTip = label
        item.isBordered = true
        item.target = self
        item.action = action
        return item
    }
}

/// `chatPaneFill` over the chat's panel surface, redrawn with the current appearance's color.
private final class ChatPaneFill: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Tokens.chatPaneFill.cgColor
    }
}
