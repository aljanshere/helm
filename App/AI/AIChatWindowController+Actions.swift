import AppKit
import HelmCore

/// What ⌘K, the input bar's +, and the sidebar's context menu offer in AI Chat. New Chat lives in the toolbar and
/// on ⌘N through the main menu.
enum AIChatAction: String, CaseIterable {
    case changeModel, chatSettings, openAISettings, archive, stopReply, delete
    /// Quick AI's own: the window has New Chat in its toolbar, and copies with ⌘C from the transcript.
    case newChat, openInWindow, copyReply

    var keys: KeyCombo? {
        let text: String? = switch self {
        case .changeModel: "shift+cmd+m"
        case .chatSettings: "shift+cmd+,"
        case .openAISettings: "opt+cmd+,"
        case .stopReply: "cmd+."
        case .delete: "ctrl+x"
        case .newChat: "cmd+n"
        case .openInWindow: "cmd+o"
        case .copyReply: "shift+cmd+c"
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
        case .newChat: "New Chat"
        case .openInWindow: "Open in AI Chat"
        case .copyReply: "Copy Last Reply"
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

    /// Quick AI lists models in place of the picker, because a popover would take the keyboard and hide the launcher.
    /// Archive and Delete stay in the window, where the chat list shows what they change.
    var quickAIActionSections: [ActionSection] {
        let hasReply = messages.contains { $0.role == .assistant }
        let first: [AIChatAction] = [.newChat, .openInWindow] + (hasReply ? [.copyReply] : [])
        let streams = active?.chat == selected && selected != nil
        let second: [AIChatAction] = (streams ? [.stopReply] : []) + [.openAISettings]
        let models = Action(
            id: AIChatAction.changeModel.rawValue, title: "Change Model…", shortcut: AIChatAction.changeModel.keys,
            kind: .submenu(modelSections)
        )
        return [
            ActionSection(title: nil, actions: [models] + first.map { $0.action(isArchived: false) }),
            ActionSection(title: nil, actions: second.map { $0.action(isArchived: false) })
        ]
    }

    /// Every configured model under its provider's name; an action's id is the choice it picks.
    var modelSections: [ActionSection] {
        providers.map { provider in
            ActionSection(title: provider.name, actions: provider.models.map { model in
                let choice = AIModelChoice(providerID: provider.id, model: model)
                return Action(
                    id: Self.modelActionPrefix + provider.id + "/" + model,
                    title: ModelPickerController.title(of: choice, in: providers),
                    icon: choice == currentChoice ? .symbol("checkmark") : nil
                )
            })
        }.filter { !$0.actions.isEmpty }
    }

    static let modelActionPrefix = "model:"

    /// Runs a Quick AI action or model row; false when `id` is neither.
    func runQuickAI(_ id: String) -> Bool {
        if id.hasPrefix(Self.modelActionPrefix) {
            let choice = AIModelChoice.all(providers).first {
                Self.modelActionPrefix + $0.providerID + "/" + $0.model == id
            }
            if let choice { pick(choice) }
            return choice != nil
        }
        guard let command = AIChatAction(rawValue: id) else { return false }
        run(command, on: selected)
        return true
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
        guard let window, !actionPanel.isOpen else { return }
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
        // The list is centered on the window and hangs from a fixed top, so it shrinks upward as the search filters.
        let width = ActionPanelWindow.chatWidth
        actionPanel.setFrame(NSRect(
            x: window.frame.midX - width / 2, y: window.frame.maxY - ActionPanelWindow.chatTop - height,
            width: width, height: height
        ), display: false)
        if !actionPanel.isVisible { actionPanel.alphaValue = 0 }
        window.addChildWindow(actionPanel, ordered: .above)
        actionPanel.makeKeyAndOrderFront(nil)
        actionPanel.fade(in: true)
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
        guard actionPanel.isOpen else { return }
        dismissActionPanel()
        window?.makeKeyAndOrderFront(nil)
    }

    /// Hides the list without taking key back, so another app or window that took the keyboard keeps it.
    func dismissActionPanel() {
        if let actionPanelClickMonitor { NSEvent.removeMonitor(actionPanelClickMonitor) }
        actionPanelClickMonitor = nil
        window?.removeChildWindow(actionPanel)
        actionPanel.fade(in: false)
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
        case .newChat, .openInWindow, .copyReply: runQuickAI(command, on: chat)
        }
    }

    private func runQuickAI(_ command: AIChatAction, on chat: ChatID?) {
        if command == .newChat { return newChat(nil) }
        if command == .openInWindow {
            let request = AIChatRequest(query: nil, keyDown: nil, chat: chat)
            NSApp.sendAction(#selector(AppDelegate.openAIChat(_:)), to: nil, from: request)
            return
        }
        guard let reply = messages.last(where: { $0.role == .assistant }) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(reply.text, forType: .string)
        showToast("Copied Reply", style: .success)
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
        let shown = item.isCollapsed
        setPane(item, shown: shown)
        window?.makeFirstResponder(shown ? chatSettings.firstField : input)
        log.notice("ai.settings.shown=\(shown)")
    }

    /// Shows or hides a side pane inside the window's frame, which never changes. A pane that opens hides the other
    /// side pane when the chat would be narrower than `chatMinWidth` beside both.
    func setPane(_ item: NSSplitViewItem, shown: Bool, animated: Bool = true) {
        guard item.isCollapsed == shown, let window else { return }
        let others = split.splitViewItems.filter { $0 !== item && $0.viewController !== windowPane && !$0.isCollapsed }
        let width = { (pane: NSSplitViewItem) in max(pane.minimumThickness, pane.viewController.view.frame.width) }
        let room = window.contentLayoutRect.width - width(item) - others.map(width).reduce(0, +)
        guard shown, room < Self.chatMinWidth else {
            (animated ? item.animator() : item).isCollapsed = !shown
            return
        }
        guard animated else {
            for pane in others { pane.isCollapsed = true }
            item.isCollapsed = false
            return
        }
        // One pane closing while the other opens in the same animation widens the window by their difference
        // (measured in the verify VM), so the other pane slides out first.
        let index = split.splitViewItems.firstIndex { $0 === item }
        NSAnimationContext.runAnimationGroup { _ in
            for pane in others { pane.animator().isCollapsed = true }
        } completionHandler: { [weak self] in
            // AppKit runs the completion on the main thread.
            MainActor.assumeIsolated {
                guard let self, let index else { return }
                self.split.splitViewItems[index].animator().isCollapsed = false
            }
        }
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
        // At once, so the popover's arrow lands on the Model button where it ends up.
        if let item = split.splitViewItems.last { setPane(item, shown: true, animated: false) }
        let picker = ModelPickerController(providers: providers, current: currentChoice) { [unowned self] choice in
            pick(choice)
        }
        modelPicker.contentViewController = picker
        modelPicker.behavior = .transient
        modelPicker.animates = false
        split.view.layoutSubtreeIfNeeded()
        let button = chatSettings.modelButton
        modelPicker.show(relativeTo: button.bounds, of: button, preferredEdge: button.isFlipped ? .maxY : .minY)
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
