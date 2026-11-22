import AppKit
import HelmCore

extension PanelController {
    private func sections(for item: RootItem?) -> [ActionSection] {
        guard let item else { return [] }
        let isRunning = if case .application(let app) = item.kind {
            app.bundleID.map(runningBundleIDs.contains) ?? false
        } else {
            false
        }
        let isFavorite = preferences[item.id].favoriteOrder != nil
        return ItemAction.sections(for: item, isRunning: isRunning, isFavorite: isFavorite, pastingTo: pasteDestination)
    }

    var selectedActions: [Action] {
        sections(for: activeList?.selectedItem).flatMap(\.actions)
    }

    func run(_ keys: KeyCombo, on item: RootItem?) -> Bool {
        guard let item, let action = sections(for: item).flatMap(\.actions).first(where: { $0.shortcut == keys })
        else { return false }
        run(action, on: item)
        return true
    }

    /// ⌘↵ submits a form. Esc pops it here too, because a dropdown has no field editor to send `cancelOperation:`.
    private func handleOnScreen(_ shortcut: Shortcut) -> Bool {
        switch (navigation.top?.content, shortcut) {
        case (let form as FormScreenController, .secondaryAction): form.submit()
        case (is FormScreenController, .escape): escape(searchHasText: false)
        case (let screen as PermissionScreen, .primaryAction): screen.openSettings()
        case (let screen as ClipboardHistoryScreen, .filterDropdown): screen.openFilter()
        case (let screen as GridScreenController, .filterDropdown): screen.openFilter()
        case (let screen as SearchFilesScreen, .filterDropdown): screen.openFilter()
        case (let list as ListScreenController, .primaryAction) where list.isShowingEmptyList,
             (let list as ListScreenController, .create): return openCreate(of: list)
        default: return false
        }
        return true
    }

    func handle(_ shortcut: Shortcut) -> Bool {
        if handleInCompactPanel(shortcut) || handleOnGrid(shortcut) || handleOnScreen(shortcut)
            || moveArgumentFocus(shortcut) || shortcut == .nextField && quickAI() { return true }
        switch shortcut {
        case .previousRow: activeList?.moveSelection(by: -1)
        case .nextRow: activeList?.moveSelection(by: 1)
        case .previousSection: activeList?.moveSection(by: -1)
        case .nextSection: activeList?.moveSection(by: 1)
        case .closeWindow: send(.close(.default, at: Date()))
        case .popToRoot: send(.popToRootRequested)
        case .toggleActionPanel: openActionPanel()
        case .toggleAboutMenu: openAboutMenu()
        default: return run(ShortcutTable.keys(for: shortcut), on: activeList?.selectedItem)
        }
        return true
    }

    /// An inline editor gets every key first, and its recorder refuses the reserved combos itself.
    func handleActionPanelKeys(_ keys: KeyCombo) -> Bool {
        guard !actionList.isEditing else { return false }
        switch ShortcutTable.shortcut(for: keys) {
        case .toggleActionPanel, .toggleAboutMenu:
            closeActionPanel()
            return true
        case .closeWindow:
            send(.close(.default, at: Date()))
            return true
        default: break
        }
        return runAbout(keys) || runOnGrid(keys) || runOnQuickAI(keys) || run(keys, on: actionPanelItem)
    }

    /// ⌘K keeps the item it opened on, because an app rescan while it shows resets the launcher's selection.
    func openActionPanel(_ given: [ActionSection]? = nil) {
        actionPanelItem = activeList?.selectedItem
        let sections = given ?? gridActionSections ?? quickAIActionSections ?? sections(for: actionPanelItem)
        guard !sections.isEmpty else { return }
        aboutPill.hideTooltip()
        let height = actionList.show(sections)
        actionPanel.setFrame(ActionPanelWindow.frame(in: panel.frame, height: height), display: false)
        panel.addChildWindow(actionPanel, ordered: .above)
        actionPanel.orderFront(nil)
        actionPanel.makeKey()
        log.notice("action_panel.shown actions=\(sections.flatMap(\.actions).count)")
    }

    func closeActionPanel() {
        guard actionPanel.isVisible else { return }
        panel.makeKey()
        panel.removeChildWindow(actionPanel)
        actionPanel.orderOut(nil)
        // Dropping the editor stops its recorder's pending save, so hidden keys never save later.
        actionList.closeEditor()
    }

    func run(_ action: Action, on item: RootItem) {
        log.notice("action.run id=\(action.id, privacy: .public) item=\(item.id.raw, privacy: .public)")
        if refusedOnDesktop(action.id, on: item.kind) { return }
        if case .snippet(let id) = item.kind { return runSnippetAction(action, on: id) }
        if case .menuItem = item.kind { return runMenuItem(item) }
        if case .clipboard(let entry) = item.kind { return runClipboardAction(action, on: entry) }
        if case .window = item.kind { return runWindowAction(action, on: item) }
        if case .windowLayout(let id) = item.kind { return runWindowLayoutAction(action, on: item, id: id) }
        guard case .file(let file) = item.kind else { return runItemAction(action, on: item) }
        runFileAction(action, on: file)
    }

    private func runItemAction(_ action: Action, on item: RootItem) {
        guard let itemAction = ItemAction(rawValue: action.id) else { return }
        switch (itemAction, item.kind) {
        case (.open, .application(let app)):
            open(item, app)
        case (.open, .command(let command)):
            let term = rootSearchTerm
            let query = navigation.top == nil && fallbackIDs.contains(item.id) ? header.field.stringValue : nil
            openCommand(command, byHotkey: false, query: query) { [unowned self] in
                recordVisit(item.id, term: term)
            }
        case (.open, .quicklink(let id)), (.edit, .quicklink(let id)), (.duplicate, .quicklink(let id)),
             (.delete, .quicklink(let id)):
            runQuicklinkAction(itemAction, on: id)
        case (.open, .color(let color)):
            copyColor(color, on: panel.screen?.frame)
        case (.showInFinder, .application(let app)):
            send(.commandRan(closesWindow: true, at: Date()))
            NSWorkspace.shared.activateFileViewerSelecting([app.url])
        case (.copyPath, .application(let app)):
            copy(app.url.path, hud: "Copied Path")
        case (.copyAnswer, .calculator(let result)), (.copyExpression, .calculator(let result)):
            copyCalculation(itemAction, result: result, expression: item.title)
        case (.quit, .application(let app)), (.forceQuit, .application(let app)):
            let running = app.bundleID.map(NSRunningApplication.runningApplications(withBundleIdentifier:)) ?? []
            running.forEach { _ = itemAction == .quit ? $0.terminate() : $0.forceTerminate() }
            send(.commandRan(closesWindow: true, at: Date()))
        default:
            runPreferenceAction(itemAction, on: item)
        }
    }
}
