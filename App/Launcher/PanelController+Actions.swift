import AppKit
import HelmCore

extension PanelController {
    private func sections(for item: RootItem?) -> [ActionSection] {
        guard let item else { return [] }
        // Helm's own row offers no Hide, Quit, or Restart: Helm cannot reopen itself once it quits.
        let isRunning = if case .application(let app) = item.kind, app.bundleID != Bundle.main.bundleIdentifier {
            app.bundleID.map(runningBundleIDs.contains) ?? false
        } else {
            false
        }
        let isFavorite = preferences[item.id].favoriteOrder != nil
        return ItemAction.sections(for: item, isRunning: isRunning, isFavorite: isFavorite, pastingTo: pasteDestination)
    }

    /// The title of ↵ in the footer. A file row's is its `FileActions.open`, without building its action list.
    var primaryActionTitle: String? {
        if case .file = actionItem?.kind { return FileActions.open.title }
        return sections(for: actionItem).flatMap(\.actions).first?.title
    }

    func run(_ keys: KeyCombo, on item: RootItem?) -> Bool {
        run(keys, among: sections(for: item).flatMap(\.actions), on: item)
    }

    private func run(_ keys: KeyCombo, among actions: [Action], on item: RootItem?) -> Bool {
        guard let item, let action = actions.first(where: { $0.shortcut == keys }) else { return false }
        run(action, on: item)
        return true
    }

    /// ⌘↵ submits a form. Esc pops it here too, because a dropdown has no field editor to send `cancelOperation:`.
    private func handleOnScreen(_ shortcut: Shortcut) -> Bool {
        switch (navigation.top?.content, shortcut) {
        case (let form as FormScreenController, .secondaryAction): form.submit()
        case (is FormScreenController, .escape): escape(searchHasText: false)
        case (let screen as PermissionScreen, .primaryAction): screen.openSettings()
        case (let screen as HeaderCustomizing, .filterDropdown): screen.openFilter()
        case (let list as ListScreenController, .primaryAction) where list.isShowingEmptyList,
             (let list as ListScreenController, .create): return openCreate(of: list)
        default: return false
        }
        return true
    }

    func handle(_ shortcut: Shortcut) -> Bool {
        if handleInCompactPanel(shortcut) || handleOnGrid(shortcut) || handleOnScreen(shortcut)
            || moveArgumentFocus(shortcut) || shortcut == .nextField && (completePath() || quickAI()) { return true }
        switch shortcut {
        case .previousRow, .nextRow: moveSelection(by: shortcut == .nextRow ? 1 : -1)
        case .previousSection: activeList?.moveSection(by: -1)
        case .nextSection: activeList?.moveSection(by: 1)
        case .closeWindow: send(.close(.default, at: Date()))
        case .popToRoot: send(.popToRootRequested)
        case .toggleActionPanel: openActionPanel()
        case .toggleAboutMenu: openAboutMenu()
        default: return run(ShortcutTable.keys(for: shortcut), on: actionItem)
        }
        return true
    }

    /// Logs `list_move_ms`, the arrow key to the moved selection drawn, for `helmctl perf move`.
    private func moveSelection(by offset: Int) {
        guard let list = activeList else { return }
        list.moveSelection(by: offset)
        list.displayIfNeeded()
        guard let event = NSApp.currentEvent, event.type == .keyDown else { return }
        let elapsed = (ProcessInfo.processInfo.systemUptime - event.timestamp) * 1000
        perfLog.notice("list_move_ms=\(elapsed, format: .fixed(precision: 2))")
    }

    /// An inline editor gets every key first, and its recorder refuses the reserved combos itself. A row's keys
    /// match the rows ⌘K shows, so Quit still runs, and says the app is gone, after the app quits under it.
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
        return runAbout(keys) || runOnGrid(keys) || runOnQuickAI(keys)
            || run(keys, among: actionList.rootActions, on: actionPanelItem)
    }

    /// ⌘K keeps the item it opened on, because an app rescan while it shows resets the launcher's selection.
    func openActionPanel(_ given: [ActionSection]? = nil) {
        actionPanelItem = actionItem
        let sections = given ?? gridActionSections ?? quickAIActionSections ?? sections(for: actionPanelItem)
        guard !sections.isEmpty else { return }
        aboutPill.hideTooltip()
        let height = actionList.show(sections)
        actionPanel.setFrame(ActionPanelWindow.frame(in: panel.frame, height: height), display: false)
        actionPanel.present(over: panel)
        log.notice("action_panel.shown actions=\(sections.flatMap(\.actions).count)")
    }

    func closeActionPanel() {
        guard actionPanel.isShown else { return }
        panel.makeKey()
        // Cleared after the fade, off screen; a ⌘K reopen during the fade keeps the list it rendered.
        actionPanel.dismiss { [self] in actionList.clearList() }
        // Dropping the editor stops its recorder's pending save, so hidden keys never save later.
        actionList.closeEditor()
    }

    func run(_ action: Action, on item: RootItem) {
        log.notice("action.run id=\(action.id, privacy: .public) item=\(item.id.raw, privacy: .public)")
        if refusedOnDesktop(action.id, on: item.kind) { return }
        if case .snippet(let id) = item.kind { return runSnippetAction(action, on: id) }
        if case .menuItem = item.kind { return runMenuItem(item) }
        if case .translation(let card) = item.kind, let language = SourceLanguages.language(picking: action.id) {
            return pickSource(language, for: card)
        }
        if case .clipboard(let entry) = item.kind { return runClipboardAction(action, on: entry) }
        if case .window = item.kind { return runWindowAction(action, on: item) }
        if case .process(let record) = item.kind { return runProcessAction(action, on: record) }
        if case .windowLayout(let id) = item.kind { return runWindowLayoutAction(action, on: item, id: id) }
        if case .application(let app) = item.kind { return runAppAction(action, on: item, app: app) }
        guard case .file(let file) = item.kind else { return runItemAction(action, on: item) }
        runFileAction(action, on: file)
    }

    private func runItemAction(_ action: Action, on item: RootItem) {
        guard let itemAction = ItemAction(rawValue: action.id) else { return }
        switch (itemAction, item.kind) {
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
        case (.copyAnswer, .calculator(let result)), (.copyExpression, .calculator(let result)):
            copyCalculation(itemAction, result: result, expression: item.title)
        case (.copyTranslation, .translation(let card)):
            guard let translation = card.translation else { return shake() }
            copy(translation, hud: "Copied to Clipboard")
        default:
            runPreferenceAction(itemAction, on: item)
        }
    }
}
