import AppKit
import HelmCore
import os

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private static let visitDelay: TimeInterval = 0.1

    let panel = LauncherPanel()
    let surface = PanelSurface()
    let header = SearchHeader()
    let results = ResultsTableView()
    let emptyState = EmptyStateView()
    let footer = FooterPills()
    let toast = ToastPill()
    let aboutPill = AboutPill()
    let screenPill = ScreenPill()
    private let actionPanel = ActionPanelWindow()
    let actionList = ActionPanelViewController()
    let confirmAlert = ConfirmAlert()
    let hud = HUDWindow()
    let log = Logger(subsystem: "com.aljan.helm", category: "panel")
    let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    var search = RootSearch()
    var onShow: () -> Void = {}
    private let appIndex = AppIndex()
    let commands = AllCommands.registry.commands.values.map(RootItem.init(command:))
    let frecencyStore: FrecencyRepository
    let preferences: PreferencesRepository
    let quicklinks: QuicklinksRepository
    let hotkeys: HotkeyCenter
    private let settings: SettingsStore
    private let policy: ActivationPolicy
    var frecency: [ItemID: FrecencyRecord]
    private(set) var apps: [RootItem] = []
    /// Commands, apps, and quicklinks, rebuilt when one of them changes rather than on every keystroke.
    private(set) var items: [RootItem] = []
    /// The rows of root search's `Use "<term>" with…` section.
    var fallbackIDs: Set<ItemID> = []
    private(set) var shownQuery = ""
    var navigation = NavigationStack<any PushedScreen>()
    private var runningBundleIDs: Set<String> = []
    private var state = PanelState.initial
    private var popToRootTimer: Timer?
    private var actionPanelItem: RootItem?
    private(set) var previousApp: NSRunningApplication?

    init(
        frecencyStore: FrecencyRepository, frecency: [ItemID: FrecencyRecord], preferences: PreferencesRepository,
        quicklinks: QuicklinksRepository, hotkeys: HotkeyCenter, settings: SettingsStore, policy: ActivationPolicy
    ) {
        self.frecencyStore = frecencyStore
        self.preferences = preferences
        self.quicklinks = quicklinks
        self.hotkeys = hotkeys
        self.frecency = frecency
        self.settings = settings
        self.policy = policy
        super.init()
        makeSurface()
        toast.onHiddenChange = { [unowned self] _ in updateLeftPill() }
        panel.contentView = surface
        surface.layoutSubtreeIfNeeded()
        panel.delegate = self
        panel.onShortcut = { [unowned self] shortcut in handle(shortcut) }
        actionPanel.contentViewController = actionList
        actionPanel.delegate = self
        actionPanel.onKeys = { [unowned self] keys in handleActionPanelKeys(keys) }
        confirmAlert.delegate = self
        actionList.onRun = { [unowned self] action in
            if let actionPanelItem { run(action, on: actionPanelItem) }
        }
        actionList.onClose = { [unowned self] in closeActionPanel() }
        header.onEscape = { [unowned self] in escape(searchHasText: !header.field.stringValue.isEmpty) }
        header.onBack = { [unowned self] in popScreen() }
        header.onDeleteInEmptyField = { [unowned self] in send(.backspaceInEmptyField(navigation.context)) }
        header.onChange = { [unowned self] in searchTextChanged() }
        header.onShortcut = { [unowned self] shortcut in handle(shortcut) }
        results.onSelectionChange = { [unowned self] in selectionChanged() }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.runningAppsChanged() }
            }
        }
        runningAppsChanged()
        registerItemHotkeys()
        rebuildItems()
        Task { await refreshApps() }
    }

    private func makeSurface() {
        for view in [header, emptyState, results, footer, aboutPill, screenPill, toast] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            surface.addSubview(view)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: surface.topAnchor),
            header.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            emptyState.topAnchor.constraint(equalTo: header.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            emptyState.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
            results.topAnchor.constraint(equalTo: header.bottomAnchor),
            results.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: Tokens.listPadding),
            results.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -Tokens.listPadding),
            results.bottomAnchor.constraint(equalTo: surface.bottomAnchor),
            footer.trailingAnchor.constraint(equalTo: surface.trailingAnchor, constant: -Tokens.footerInset),
            footer.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Tokens.footerInset),
            toast.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: Tokens.footerInset),
            toast.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Tokens.footerInset),
            aboutPill.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: Tokens.footerInset),
            aboutPill.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Tokens.footerInset),
            screenPill.leadingAnchor.constraint(equalTo: surface.leadingAnchor, constant: Tokens.footerInset),
            screenPill.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Tokens.footerInset)
        ])
    }

    func hotkeyPressed() {
        send(.hotkey(Date()))
    }

    func open() {
        guard case .hidden = state else { return }
        send(.hotkey(Date()))
    }

    func close() {
        send(.close(.default, at: Date()))
    }

    /// Opening ⌘K or the confirm alert orders the child in before it takes key, so a launcher resign while a child
    /// shows is a resign to its own child. A child's resign is read on the next turn, once AppKit has picked the new
    /// key window.
    func windowDidResignKey(_ notification: Notification) {
        guard let child = notification.object as? NSWindow, child !== panel else {
            send(.resignedKey(toOwnChildWindow: actionPanel.isVisible || confirmAlert.isVisible, at: Date()))
            return
        }
        DispatchQueue.main.async { [self] in
            if panel.isKeyWindow, child === actionPanel { closeActionPanel() }
            if panel.isKeyWindow, child === confirmAlert { cancelAlert() }
            // Delete from ⌘K hands key from the ⌘K panel to the launcher and on to the alert in one turn.
            guard !panel.isKeyWindow, !confirmAlert.isKeyWindow else { return }
            send(.resignedKey(toOwnChildWindow: false, at: Date()))
        }
    }

    func send(_ event: PanelEvent) {
        let timeout = TimeInterval(settings.value(.popToRootTimeout))
        let (next, effects) = state.reduce(event, popToRootTimeout: timeout)
        state = next
        effects.forEach(run)
    }

    private func run(_ effect: PanelEffect) {
        switch effect {
        case .show: show()
        case .hide: hide()
        case .clearSearch:
            header.field.stringValue = ""
            refreshSearch()
            focusTop()
        case .popToRoot: popToRoot()
        case .popScreen: popScreen()
        case .scheduleTimer(let date):
            popToRootTimer?.invalidate()
            let timer = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.send(.timerFired) }
            }
            timer.tolerance = 0.1
            RunLoop.main.add(timer, forMode: .common)
            popToRootTimer = timer
        case .cancelTimer:
            popToRootTimer?.invalidate()
            popToRootTimer = nil
        }
    }

    private func show() {
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid() {
            previousApp = front
        }
        guard let screen = PanelFrame.screen(under: NSEvent.mouseLocation, in: NSScreen.screens.map(\.frame)) else {
            log.error("panel.show failed: no screen")
            return
        }
        // Turning `.accessory` while Helm is the active app makes macOS deactivate Helm, so the panel would resign
        // key and hide. Over Helm's own active Settings window the panel keeps the regular policy.
        let overOtherApp = !NSApp.isActive
        policy.update { $0.panelShows = overOtherApp }
        panel.setFrame(PanelFrame.frame(for: screen), display: false)
        panel.ignoresMouseEvents = false
        panel.alphaValue = 1
        panel.makeKeyAndOrderFront(nil)
        hotkeys.holdPopToRoot(true)
        focusTop()
        log.notice("panel.shown previous=\(self.previousApp?.bundleIdentifier ?? "none", privacy: .public)")
        Task { await refreshApps() }
        onShow()
    }

    private func hide() {
        panel.removeChildWindow(actionPanel)
        actionPanel.orderOut(nil)
        actionList.closeEditor()
        confirmAlert.dismiss()
        toast.dismiss()
        panel.ignoresMouseEvents = true
        panel.alphaValue = 0
        panel.orderOut(nil)
        policy.update { $0.panelShows = false }
        hotkeys.holdPopToRoot(false)
        log.notice("panel.hidden")
    }

    private func refreshApps() async {
        guard let records = await appIndex.refreshIfChanged() else { return }
        IconCache.shared.removeAll()
        apps = records.map(RootItem.init(app:))
        rebuildItems()
        if navigation.top == nil { showResults(keeping: results.selectedItem?.id) }
    }

    func rebuildItems() {
        items = commands + apps + quicklinkRootItems
    }

    private func runningAppsChanged() {
        runningBundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        results.updateRunning(runningBundleIDs)
    }

    func showResults(keeping kept: ItemID? = nil) {
        shownQuery = header.field.stringValue
        let sections = search.sections(
            for: header.field.stringValue, items: items, frecency: frecency, preferences: preferences.all, now: Date()
        )
        results.preferences = preferences.all
        showRootSections(sections, keeping: kept)
        // A preference change on a pushed screen refreshes root search, which stays hidden under the screen.
        let isPushed = navigation.top != nil
        results.isHidden = sections.isEmpty || isPushed
        emptyState.isHidden = !sections.isEmpty || isPushed
    }

    private func refreshSearch() {
        switch navigation.top?.content {
        case let list as ListScreenController: list.filter(header.field.stringValue)
        case let grid as GridScreenController: grid.filter(header.field.stringValue)
        default: showResults()
        }
    }

    private func searchTextChanged() {
        if focusArgumentsOnAliasSpace() { return }
        refreshSearch()
        activeList?.displayIfNeeded()
        guard let event = NSApp.currentEvent, event.type == .keyDown else { return }
        let elapsed = (ProcessInfo.processInfo.systemUptime - event.timestamp) * 1000
        let length = header.field.stringValue.count
        perfLog.notice("keystroke_render_ms=\(elapsed, format: .fixed(precision: 2)) query_length=\(length)")
    }
}

extension PanelController {
    private func sections(for item: RootItem?) -> [ActionSection] {
        guard let item else { return [] }
        let isRunning = if case .application(let app) = item.kind {
            app.bundleID.map(runningBundleIDs.contains) ?? false
        } else {
            false
        }
        return ItemAction.sections(
            for: item, isRunning: isRunning, isFavorite: preferences[item.id].favoriteOrder != nil
        )
    }

    var selectedActions: [Action] {
        sections(for: activeList?.selectedItem).flatMap(\.actions)
    }

    private func run(_ keys: KeyCombo, on item: RootItem?) -> Bool {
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
        default: return false
        }
        return true
    }

    private func handle(_ shortcut: Shortcut) -> Bool {
        if handleOnGrid(shortcut) || handleOnScreen(shortcut) || moveArgumentFocus(shortcut) { return true }
        switch shortcut {
        case .previousRow: activeList?.moveSelection(by: -1)
        case .nextRow: activeList?.moveSelection(by: 1)
        case .previousSection: activeList?.moveSection(by: -1)
        case .nextSection: activeList?.moveSection(by: 1)
        case .closeWindow: send(.close(.default, at: Date()))
        case .popToRoot: send(.popToRootRequested)
        case .toggleActionPanel: openActionPanel()
        case .toggleAboutMenu: aboutPill.showMenu()
        default: return run(ShortcutTable.keys(for: shortcut), on: activeList?.selectedItem)
        }
        return true
    }

    /// An inline editor gets every key first, and its recorder refuses the reserved combos itself.
    private func handleActionPanelKeys(_ keys: KeyCombo) -> Bool {
        guard !actionList.isEditing else { return false }
        if ShortcutTable.shortcut(for: keys) == .toggleActionPanel {
            closeActionPanel()
            return true
        }
        return run(keys, on: actionPanelItem)
    }

    /// ⌘K keeps the item it opened on, because an app rescan while it shows resets the launcher's selection.
    private func openActionPanel() {
        actionPanelItem = activeList?.selectedItem
        let sections = sections(for: actionPanelItem)
        guard !sections.isEmpty else { return }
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

    func dismissAlert() {
        confirmAlert.dismiss()
        panel.makeKey()
    }

    private func run(_ action: Action, on item: RootItem) {
        guard let itemAction = ItemAction(rawValue: action.id) else { return }
        log.notice("action.run id=\(action.id, privacy: .public) item=\(item.id.raw, privacy: .public)")
        switch (itemAction, item.kind) {
        case (.open, .application(let app)):
            open(item, app)
        case (.open, .command(let command)):
            let term = rootSearchTerm
            openCommand(command, byHotkey: false) { [unowned self] in recordVisit(item.id, term: term) }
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

    func open(_ item: RootItem, _ app: AppRecord, recordsVisit: Bool = true) {
        let term = rootSearchTerm
        Task { [weak self, log] in
            do {
                try await NSWorkspace.shared.openApplication(at: app.url, configuration: .init())
            } catch {
                log.error("open \(app.url.path, privacy: .public) failed: \(error, privacy: .public)")
                return
            }
            guard recordsVisit else { return }
            try? await Task.sleep(for: .seconds(Self.visitDelay))
            self?.recordVisit(item.id, term: term)
        }
        send(.commandRan(closesWindow: true, at: Date()))
    }
}
