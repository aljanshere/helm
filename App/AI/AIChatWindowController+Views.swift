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
        inspector.minimumThickness = 280
        inspector.maximumThickness = 340
        let layout = settings.value(.aiChatLayout)
        sidebarItem.isCollapsed = !layout.showsSidebar
        inspector.isCollapsed = !layout.showsChatSettings
        split.splitViewItems = [sidebarItem, chatItem, inspector]
        // Behind-window blending replaces what draws under it in the window (the sidebar and inspector materials, the
        // window background), so each pane shows the launcher panel's surface.
        for pane in [sidebar, windowPane, chatSettings] {
            let surface = PanelSurface(cornerRadius: 0, content: NSView())
            surface.frame = pane.view.bounds
            surface.autoresizingMask = [.width, .height]
            pane.view.addSubview(surface, positioned: .below, relativeTo: nil)
        }
        window?.contentViewController = split
        layoutObservers = [sidebarItem, inspector].map { item in
            item.observe(\.isCollapsed) { [unowned self] _, _ in saveLayout() }
        }
        (window as? AIChatWindow)?.focusOrder = sidebar.keyViews + [windowPane.input] + chatSettings.keyViews

        let toolbar = NSToolbar(identifier: "helm.ai")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window?.toolbar = toolbar
        window?.toolbarStyle = .unified
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .flexibleSpace, .aiNewChat, .sidebarTrackingSeparator, .flexibleSpace, .aiActions,
         .aiChatSettings, .inspectorTrackingSeparator]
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
