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
    private let log = Logger(subsystem: "com.aljan.helm", category: "panel")
    private let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private let search = RootSearch()
    private let appIndex = AppIndex()
    private let commands = AllCommands.registry.commands.values.map(RootItem.init(command:))
    private let frecencyStore: FrecencyRepository
    private var frecency: [ItemID: FrecencyRecord]
    private var apps: [RootItem] = []
    private var runningBundleIDs: Set<String> = []
    private var state = PanelState.initial
    private var popToRootTimer: Timer?
    private var previousApp: NSRunningApplication?

    init(frecencyStore: FrecencyRepository, frecency: [ItemID: FrecencyRecord]) {
        self.frecencyStore = frecencyStore
        self.frecency = frecency
        super.init()
        let surface = PanelSurface()
        for view in [header, emptyState, results, footer] as [NSView] {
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
            footer.bottomAnchor.constraint(equalTo: surface.bottomAnchor, constant: -Tokens.footerInset)
        ])
        panel.contentView = surface
        surface.layoutSubtreeIfNeeded()
        panel.delegate = self
        panel.onClose = { [unowned self] in send(.close(.default, at: Date())) }
        header.onEscape = { [unowned self] in
            send(.escape(EscapeContext(searchHasText: !header.field.stringValue.isEmpty), at: Date()))
        }
        header.onChange = { [unowned self] in searchTextChanged() }
        header.onCommand = { [unowned self] selector in perform(selector) }
        results.onSelectionChange = { [unowned self] in
            footer.primaryTitle = results.selectedItem.flatMap { item in
                if case .application = item.kind { "Open Application" } else { nil }
            }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.runningAppsChanged() }
            }
        }
        runningAppsChanged()
        Task { await refreshApps() }
    }

    func hotkeyPressed() {
        send(.hotkey(Date()))
    }

    func windowDidResignKey(_ notification: Notification) {
        send(.resignedKey(toOwnChildWindow: NSApp.keyWindow?.parent === panel, at: Date()))
    }

    private func send(_ event: PanelEvent) {
        let (next, effects) = state.reduce(event)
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
            timer.tolerance = 1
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
        panel.setFrame(PanelFrame.frame(for: screen), display: false)
        panel.ignoresMouseEvents = false
        panel.alphaValue = 1
        panel.makeKeyAndOrderFront(nil)
        header.field.selectText(nil)
        log.notice("panel.shown previous=\(self.previousApp?.bundleIdentifier ?? "none", privacy: .public)")
        Task { await refreshApps() }
    }

    private func hide() {
        panel.ignoresMouseEvents = true
        panel.alphaValue = 0
        panel.orderOut(nil)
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

    private func showResults() {
        let sections = search.sections(
            for: header.field.stringValue, items: commands + apps, frecency: frecency, now: Date()
        )
        results.show(sections)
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

    private func perform(_ selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveUp(_:)): results.moveSelection(by: -1)
        case #selector(NSResponder.moveDown(_:)): results.moveSelection(by: 1)
        case #selector(NSResponder.moveToBeginningOfDocument(_:)): results.moveSection(by: -1)
        case #selector(NSResponder.moveToEndOfDocument(_:)): results.moveSection(by: 1)
        case #selector(NSResponder.insertNewline(_:)): openSelection()
        default: return false
        }
        return true
    }

    private func openSelection() {
        guard let item = results.selectedItem, case .application(let app) = item.kind else { return }
        Task { [log] in
            do {
                try await NSWorkspace.shared.openApplication(at: app.url, configuration: .init())
            } catch {
                log.error("open \(app.url.path, privacy: .public) failed: \(error, privacy: .public)")
            }
        }
        send(.close(.default, at: Date()))
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.visitDelay) { [weak self] in
            self?.recordVisit(item.id)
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
