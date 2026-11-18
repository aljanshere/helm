import AppKit
import HelmCore
import os

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private static let visitDelay: TimeInterval = 0.1

    private let panel = LauncherPanel()
    private let header = SearchHeader()
    private let results = ResultsTableView()
    private let emptyState = EmptyStateView()
    private let footer = FooterPills()
    let toast = ToastPill()
    private let aboutPill = AboutPill()
    private let actionPanel = ActionPanelWindow()
    let actionList = ActionPanelViewController()
    private let hud = HUDWindow()
    let log = Logger(subsystem: "com.aljan.helm", category: "panel")
    private let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private let search = RootSearch()
    private let appIndex = AppIndex()
    let commands = AllCommands.registry.commands.values.map(RootItem.init(command:))
    private let frecencyStore: FrecencyRepository
    let preferences: PreferencesRepository
    let hotkeys: HotkeyCenter
    private let settings: SettingsStore
    private let policy: ActivationPolicy
    private var frecency: [ItemID: FrecencyRecord]
    private(set) var apps: [RootItem] = []
    private var runningBundleIDs: Set<String> = []
    private var state = PanelState.initial
    private var popToRootTimer: Timer?
    private var actionPanelItem: RootItem?
    private var previousApp: NSRunningApplication?

    init(
        frecencyStore: FrecencyRepository, frecency: [ItemID: FrecencyRecord], preferences: PreferencesRepository,
        hotkeys: HotkeyCenter, settings: SettingsStore, policy: ActivationPolicy
    ) {
        self.frecencyStore = frecencyStore
        self.preferences = preferences
        self.hotkeys = hotkeys
        self.frecency = frecency
        self.settings = settings
        self.policy = policy
        super.init()
        let surface = makeSurface()
        toast.onHiddenChange = { [unowned self] isHidden in aboutPill.isHidden = !isHidden }
        panel.contentView = surface
        surface.layoutSubtreeIfNeeded()
        panel.delegate = self
        panel.onShortcut = { [unowned self] shortcut in handle(shortcut) }
        actionPanel.contentViewController = actionList
        actionPanel.delegate = self
        actionPanel.onKeys = { [unowned self] keys in handleActionPanelKeys(keys) }
        actionList.onRun = { [unowned self] action in
            if let actionPanelItem { run(action, on: actionPanelItem) }
        }
        actionList.onClose = { [unowned self] in closeActionPanel() }
        header.onEscape = { [unowned self] in
            send(.escape(EscapeContext(searchHasText: !header.field.stringValue.isEmpty), at: Date()))
        }
        header.onChange = { [unowned self] in searchTextChanged() }
        header.onShortcut = { [unowned self] shortcut in handle(shortcut) }
        results.onSelectionChange = { [unowned self] in footer.primaryTitle = selectedActions.first?.title }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.runningAppsChanged() }
            }
        }
        runningAppsChanged()
        registerItemHotkeys()
        Task { await refreshApps() }
    }

    private func makeSurface() -> PanelSurface {
        let surface = PanelSurface()
        for view in [header, emptyState, results, footer, aboutPill, toast] as [NSView] {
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
            aboutPill.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Tokens.footerInset)
        ])
        return surface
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

    /// Opening ⌘K orders its panel in before it takes key, so a launcher resign while ⌘K shows is a resign to its
    /// own child. A ⌘K resign is read on the next turn, once AppKit has picked the new key window.
    func windowDidResignKey(_ notification: Notification) {
        guard notification.object as? NSWindow === actionPanel else {
            send(.resignedKey(toOwnChildWindow: actionPanel.isVisible, at: Date()))
            return
        }
        DispatchQueue.main.async { [self] in
            guard !panel.isKeyWindow else {
                closeActionPanel()
                return
            }
            send(.resignedKey(toOwnChildWindow: false, at: Date()))
        }
    }

    private func send(_ event: PanelEvent) {
        let timeout = TimeInterval(settings.value(.popToRootTimeout))
        let (next, effects) = state.reduce(event, popToRootTimeout: timeout)
        state = next
        effects.forEach(run)
    }

    private func run(_ effect: PanelEffect) {
        switch effect {
        case .show: show()
        case .hide: hide()
        case .clearSearch, .popToRoot:
            header.field.stringValue = ""
            showResults()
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
        header.field.selectText(nil)
        log.notice("panel.shown previous=\(self.previousApp?.bundleIdentifier ?? "none", privacy: .public)")
        Task { await refreshApps() }
    }

    private func hide() {
        panel.removeChildWindow(actionPanel)
        actionPanel.orderOut(nil)
        actionList.closeEditor()
        toast.dismiss()
        panel.ignoresMouseEvents = true
        panel.alphaValue = 0
        panel.orderOut(nil)
        policy.update { $0.panelShows = false }
        log.notice("panel.hidden")
    }

    private func refreshApps() async {
        guard let records = await appIndex.refreshIfChanged() else { return }
        IconCache.shared.removeAll()
        apps = records.map(RootItem.init(app:))
        showResults()
    }

    private func runningAppsChanged() {
        runningBundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        results.updateRunning(runningBundleIDs)
    }

    func showResults(keeping kept: ItemID? = nil) {
        let sections = search.sections(
            for: header.field.stringValue, items: commands + apps, frecency: frecency, preferences: preferences.all,
            now: Date()
        )
        results.preferences = preferences.all
        results.show(sections, keeping: kept)
        results.isHidden = sections.isEmpty
        emptyState.isHidden = !sections.isEmpty
    }

    private func searchTextChanged() {
        showResults()
        results.displayIfNeeded()
        guard let event = NSApp.currentEvent, event.type == .keyDown else { return }
        let elapsed = (ProcessInfo.processInfo.systemUptime - event.timestamp) * 1000
        let length = header.field.stringValue.count
        perfLog.notice("keystroke_render_ms=\(elapsed, format: .fixed(precision: 2)) query_length=\(length)")
    }

}

extension PanelController {
    private func sections(for item: RootItem?) -> [ActionSection] {
        guard let item, case .application(let app) = item.kind else { return [] }
        return AppAction.sections(
            for: app, isRunning: app.bundleID.map(runningBundleIDs.contains) ?? false,
            isFavorite: preferences[item.id].favoriteOrder != nil
        )
    }

    private var selectedActions: [Action] {
        sections(for: results.selectedItem).flatMap(\.actions)
    }

    private func run(_ keys: KeyCombo, on item: RootItem?) -> Bool {
        guard let item, let action = sections(for: item).flatMap(\.actions).first(where: { $0.shortcut == keys })
        else { return false }
        run(action, on: item)
        return true
    }

    private func handle(_ shortcut: Shortcut) -> Bool {
        switch shortcut {
        case .previousRow: results.moveSelection(by: -1)
        case .nextRow: results.moveSelection(by: 1)
        case .previousSection: results.moveSection(by: -1)
        case .nextSection: results.moveSection(by: 1)
        case .closeWindow: send(.close(.default, at: Date()))
        case .toggleActionPanel: openActionPanel()
        case .toggleAboutMenu: aboutPill.showMenu()
        default: return run(ShortcutTable.keys(for: shortcut), on: results.selectedItem)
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
        actionPanelItem = results.selectedItem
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

    private func run(_ action: Action, on item: RootItem) {
        guard case .application(let app) = item.kind, let appAction = AppAction(rawValue: action.id) else { return }
        log.notice("action.run id=\(action.id, privacy: .public) item=\(item.id.raw, privacy: .public)")
        switch appAction {
        case .open:
            open(item, app)
        case .showInFinder:
            send(.commandRan(closesWindow: true, at: Date()))
            NSWorkspace.shared.activateFileViewerSelecting([app.url])
        case .copyPath:
            let screen = panel.screen?.frame
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(app.url.path, forType: .string)
            send(.commandRan(closesWindow: true, at: Date()))
            if let screen { hud.show("Copied Path", on: screen) }
        case .quit, .forceQuit:
            let running = app.bundleID.map(NSRunningApplication.runningApplications(withBundleIdentifier:)) ?? []
            running.forEach { _ = appAction == .quit ? $0.terminate() : $0.forceTerminate() }
            send(.commandRan(closesWindow: true, at: Date()))
        case .resetRanking:
            resetRanking(item.id)
        default:
            runPreferenceAction(appAction, on: item)
        }
    }

    func open(_ item: RootItem, _ app: AppRecord, recordsVisit: Bool = true) {
        Task { [weak self, log] in
            do {
                try await NSWorkspace.shared.openApplication(at: app.url, configuration: .init())
            } catch {
                log.error("open \(app.url.path, privacy: .public) failed: \(error, privacy: .public)")
                return
            }
            guard recordsVisit else { return }
            try? await Task.sleep(for: .seconds(Self.visitDelay))
            self?.recordVisit(item.id)
        }
        send(.commandRan(closesWindow: true, at: Date()))
    }

    private func resetRanking(_ item: ItemID) {
        closeActionPanel()
        send(.commandRan(closesWindow: false, at: Date()))
        Task { [weak self, frecencyStore, log] in
            do {
                try await frecencyStore.delete(item)
            } catch {
                log.error("frecency.delete failed item=\(item.raw, privacy: .public): \(error, privacy: .public)")
                self?.toast.show("Failed to Reset Ranking", style: .failure)
                return
            }
            guard let self else { return }
            frecency[item] = nil
            showResults()
            toast.show("Ranking Reset", style: .success)
            log.notice("frecency.reset item=\(item.raw, privacy: .public)")
        }
    }

    private func recordVisit(_ item: ItemID) {
        let term = header.field.stringValue
        let record = FrecencyRecord.visit(frecency[item], item: item, term: term, at: Date())
        frecency[item] = record
        showResults()
        log.notice("frecency.visit item=\(item.raw, privacy: .public) term=\(term, privacy: .public)")
        Task { [frecencyStore, log] in
            do {
                try await frecencyStore.save(record)
            } catch {
                log.error("frecency.save failed item=\(item.raw, privacy: .public): \(error, privacy: .public)")
            }
        }
    }
}
