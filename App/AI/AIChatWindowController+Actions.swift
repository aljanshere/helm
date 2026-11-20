import AppKit
import HelmCore

/// What ⌘K, the input bar's +, and the sidebar's context menu offer in AI Chat. New Chat lives in the toolbar and
/// on ⌘N through the main menu.
enum AIChatAction: String, CaseIterable {
    case changeModel, chatSettings, openAISettings, archive, stopReply, delete

    var keys: KeyCombo? {
        let text: String? = switch self {
        case .changeModel: "shift+cmd+m"
        case .chatSettings: "shift+cmd+,"
        case .openAISettings: "opt+cmd+,"
        case .stopReply: "cmd+."
        case .delete: "ctrl+x"
        case .archive: nil
        }
        return text.flatMap(KeyCombo.init)
    }

    func action(isArchived: Bool) -> Action {
        let title = switch self {
        case .changeModel: "Change Model…"
        case .chatSettings: "Chat Settings…"
        case .openAISettings: "Open AI Settings"
        case .archive: isArchived ? "Unarchive Chat" : "Archive Chat"
        case .stopReply: "Stop Reply"
        case .delete: "Delete Chat"
        }
        return Action(id: rawValue, title: title, shortcut: keys, style: self == .delete ? .destructive : .regular)
    }
}

extension AIChatWindowController {
    /// Archive, Stop Reply, and Delete need a chat; Stop Reply shows only while that chat's reply streams.
    func actionSections(for chat: ChatID?) -> [ActionSection] {
        let thread = chat.flatMap { repository[$0] }
        let chatActions: [AIChatAction] = thread == nil ? []
            : [.archive] + (active?.chat == chat ? [.stopReply] : []) + [.delete]
        let isArchived = thread?.isArchived ?? false
        return [
            [AIChatAction.changeModel, .chatSettings, .openAISettings], chatActions
        ].filter { !$0.isEmpty }.map { actions in
            ActionSection(title: nil, actions: actions.map { $0.action(isArchived: isArchived) })
        }
    }

    func runShortcut(_ keys: KeyCombo) -> Bool {
        if keys == KeyCombo("cmd+k") {
            openActionPanel()
            return true
        }
        guard let action = actionSections(for: selected).flatMap(\.actions).first(where: { $0.shortcut == keys }),
              let command = AIChatAction(rawValue: action.id) else { return false }
        run(command, on: selected)
        return true
    }

    @objc func openActionPanel() {
        guard let window, !actionPanel.isVisible else { return }
        actionPanel.contentViewController = actionList
        actionList.onRun = { [unowned self] action in
            if let command = AIChatAction(rawValue: action.id) { run(command, on: selected) }
        }
        actionList.onClose = { [unowned self] in closeActionPanel() }
        actionPanel.onKeys = { [unowned self] keys in
            if ["cmd+k", "cmd+w", "cmd+q"].compactMap(KeyCombo.init).contains(keys) {
                closeActionPanel()
                return true
            }
            if runShortcut(keys) { return true }
            // Any other ⌘ key goes on to the menu (⌘N, ⌘,) with the list closed, so typing never lands in its search.
            if keys.modifiers.contains(.cmd), !MainMenu.editKeys.contains(keys) { closeActionPanel() }
            return false
        }
        let height = actionList.show(actionSections(for: selected))
        // The list is centered on the window, above the input bar, and shrinks toward it as the search filters.
        let origin = NSPoint(
            x: window.frame.midX - ActionPanelWindow.width / 2,
            y: window.frame.minY + ChatPaneController.inputBarBottom + 44
        )
        actionPanel.setFrame(
            NSRect(origin: origin, size: NSSize(width: ActionPanelWindow.width, height: height)), display: false
        )
        window.addChildWindow(actionPanel, ordered: .above)
        actionPanel.makeKeyAndOrderFront(nil)
        // A click in the chat window leaves the list key, so it would stay up. Like the model picker, a click outside
        // only closes the list, so a second click on ⌘ or + toggles it.
        actionPanelClickMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [unowned self] event in
            guard event.window !== actionPanel else { return event }
            closeActionPanel()
            return nil
        }
        log.notice("ai.actions.shown")
    }

    func closeActionPanel() {
        guard actionPanel.isVisible else { return }
        dismissActionPanel()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Hides the list without taking key back, so another app or window that took the keyboard keeps it.
    func dismissActionPanel() {
        if let actionPanelClickMonitor { NSEvent.removeMonitor(actionPanelClickMonitor) }
        actionPanelClickMonitor = nil
        window?.removeChildWindow(actionPanel)
        actionPanel.orderOut(nil)
        log.notice("ai.actions.closed")
    }

    func run(_ command: AIChatAction, on chat: ChatID?) {
        log.notice("ai.action id=\(command.rawValue, privacy: .public)")
        // A command run from the list, by row or by its shortcut, closes it first, so the list never stays up behind
        // the alert or a pane it opens.
        closeActionPanel()
        switch command {
        case .changeModel: showModelPicker()
        case .chatSettings: toggleChatSettings(nil)
        case .openAISettings: NSApp.sendAction(#selector(AppDelegate.openSettings(_:)), to: nil, from: self)
        case .stopReply: stopReply()
        case .archive: if let chat { toggleArchive(chat) }
        case .delete: if let chat { confirmDelete(chat) }
        }
    }

    private func confirmDelete(_ chat: ChatID) {
        guard let window, let thread = repository[chat] else { return }
        let focus = window.firstResponder
        confirmAlert.onCancel = { [unowned self] in
            dismissAlert(focus: focus)
            log.notice("alert.cancelled")
        }
        confirmAlert.onConfirm = { [unowned self] in
            dismissAlert(focus: focus)
            delete(chat)
        }
        confirmAlert.show(
            title: "Delete Chat", message: "Are you sure you want to delete “\(thread.title)”?",
            confirmTitle: "Delete", over: window
        )
        log.notice("alert.shown title=Delete Chat")
    }

    private func dismissAlert(focus: NSResponder?) {
        confirmAlert.dismiss()
        guard let window else { return }
        window.makeKeyAndOrderFront(nil)
        // The model picker's search field closes with its popover as the alert shows, so its focus goes to the input.
        let restored = (focus as? NSView)?.window === window && window.makeFirstResponder(focus)
        if !restored { window.makeFirstResponder(input) }
    }

    private func toggleArchive(_ chat: ChatID) {
        guard let thread = repository[chat] else { return }
        change("Archive Chat") { try $0.setArchived(!thread.isArchived, for: chat) }
        select(selected)
    }

    private func delete(_ chat: ChatID) {
        if active?.chat == chat { stopReply() }
        change("Delete Chat") { try $0.delete(chat) }
        if selected == chat { chatPane.setInput("") }
        select(selected == chat ? repository.chats.first { !$0.isArchived }?.id : selected)
    }

    /// Showing the pane focuses its first field, and hiding it focuses the input bar.
    @objc func toggleChatSettings(_ sender: Any?) {
        guard let item = split.splitViewItems.last else { return }
        guard item.isCollapsed else {
            item.animator().isCollapsed = true
            window?.makeFirstResponder(input)
            log.notice("ai.settings.shown=false")
            return
        }
        showChatSettings()
        window?.makeFirstResponder(chatSettings.firstField)
        log.notice("ai.settings.shown=true")
    }

    /// The window grows, within its screen, so the chat keeps `chatMinWidth` beside the pane.
    private func showChatSettings() {
        guard let window, let item = split.splitViewItems.last, item.isCollapsed else { return }
        let others = split.splitViewItems.dropLast().filter { !$0.isCollapsed && $0.viewController !== chatPane }
        let needed = others.reduce(Self.chatMinWidth + item.minimumThickness) {
            $0 + $1.viewController.view.frame.width
        }
        let missing = needed - window.contentLayoutRect.width
        if missing > 0, let screen = window.screen?.visibleFrame {
            var frame = window.frame
            frame.size.width = min(frame.width + missing, screen.width)
            frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - frame.width))
            window.setFrame(frame, display: true)
        }
        item.isCollapsed = false
    }

    func saveLayout() {
        let items = split.splitViewItems
        guard let sidebar = items.first, let inspector = items.last else { return }
        let layout = AIChatLayout(showsSidebar: !sidebar.isCollapsed, showsChatSettings: !inspector.isCollapsed)
        guard layout != settings.value(.aiChatLayout) else { return }
        do {
            try settings.set(layout, for: .aiChatLayout)
        } catch {
            log.error("ai.layout.save failed: \(error, privacy: .public)")
        }
    }

    func showModelPicker() {
        showChatSettings()
        let picker = ModelPickerController(providers: providers, current: currentChoice) { [unowned self] choice in
            pick(choice)
        }
        modelPicker.contentViewController = picker
        modelPicker.behavior = .transient
        modelPicker.animates = false
        split.view.layoutSubtreeIfNeeded()
        let button = chatSettings.modelButton
        // The popover centers on its anchor, so the anchor moves left until the popover's right edge fits the window.
        // NSPopover shows nothing for an anchor outside its view, so the anchor lives in the window's content view.
        let content = split.view
        let frame = button.convert(button.bounds, to: content)
        // The popover's window adds about 13 pt of shadow on each side of its content.
        let half = picker.view.fittingSize.width / 2 + 20
        let anchorX = min(frame.midX, content.bounds.maxX - half)
        let anchor = NSRect(x: anchorX - 1, y: frame.minY, width: 2, height: frame.height)
        modelPicker.show(relativeTo: anchor, of: content, preferredEdge: content.isFlipped ? .maxY : .minY)
        log.notice("ai.model_picker.shown models=\(AIModelChoice.all(self.providers).count)")
    }

    /// A folder that is no directory stays unsaved, and the field says why.
    func setFolder(_ path: String) -> String? {
        let folder = path.trimmingCharacters(in: .whitespaces)
        var isDirectory: ObjCBool = false
        let expanded = (folder as NSString).expandingTildeInPath
        guard !folder.isEmpty, FileManager.default.fileExists(atPath: expanded, isDirectory: &isDirectory),
              isDirectory.boolValue else { return "No Such Folder" }
        do {
            let chat = try selected ?? repository.createChat(folder: folder).id
            try repository.setFolder(folder, for: chat)
            select(chat)
        } catch {
            log.error("ai.folder.save failed: \(error, privacy: .public)")
            return "Failed to Save Folder"
        }
        return nil
    }

    func setInstructions(_ text: String) {
        guard let selected else { return }
        change("Save Instructions") { try $0.setInstructions(text, for: selected) }
    }

    private func change(_ what: String, _ write: (ChatRepository) throws -> Void) {
        do {
            try write(repository)
        } catch {
            log.error("ai.change failed what=\(what, privacy: .public) \(error, privacy: .public)")
            showToast("Failed to \(what)", style: .failure)
        }
    }
}
