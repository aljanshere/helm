import AppKit
import ErrorReports
import HelmCore
import os

enum MenuSearchCommand {
    static let id = CommandID("helm.search-menu-items")
    static let icon = HelmCore.IconRef.tile(symbol: "filemenu.and.selection", group: .menuBar)
    static let table = [Command(id: id, title: "Search Menu Items", subtitle: "Menu Bar", icon: icon)]
}

/// The enabled leaf items of one app's menu bar, in menu order. Rows arrive one top-level menu at a time while the
/// loading bar runs.
final class MenuItemsScreen: ListScreenController, PanelShowObserver {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "menus")
    private static let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")

    /// Read on each show, so the list follows the app the launcher opened over.
    private let target: () -> NSRunningApplication?
    private let loadingBar = LoadingBar()
    /// The app the shown rows belong to.
    private var app: NSRunningApplication?
    private var entries: [ItemID: MenuEntry] = [:]
    private var rows: [RootItem] = []
    /// What the running walk found so far. It replaces the shown rows menu by menu on a first walk, and all at once
    /// when it ends on a walk of the same app again, so the list never flashes empty or partial on each show.
    private var walked: (rows: [RootItem], entries: [ItemID: MenuEntry]) = ([], [:])
    private var showsEachMenu = true
    private var walkTask: Task<Void, Never>?
    private var generation = 0
    private var walkStart: TimeInterval?

    init(target: @escaping () -> NSRunningApplication?) {
        self.target = target
        super.init(title: "Search Menu Items", icon: MenuSearchCommand.icon, sectionTitle: "Menu Items",
                   sortsByTitle: false)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        loadingBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(loadingBar)
        NSLayoutConstraint.activate([
            loadingBar.topAnchor.constraint(equalTo: view.topAnchor),
            loadingBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            loadingBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            loadingBar.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    /// Lists the target's menu items again from scratch, because enabled items change with the app's state.
    func panelWillShow() {
        walkTask?.cancel()
        let app = target()
        generation += 1
        let ticket = generation
        walked = ([], [:])
        loadViewIfNeeded()
        loadingBar.isRunning = app != nil
        if app?.processIdentifier != self.app?.processIdentifier || rows.isEmpty {
            self.app = app
            showWalked()
            showsEachMenu = true
        } else {
            showsEachMenu = false
        }
        guard let app else { return Self.log.reportError("menu.walk no target app") }
        let pid = app.processIdentifier
        let icon = app.bundleURL.map(HelmCore.IconRef.file) ?? .symbol("filemenu.and.selection")
        Self.log.notice("menu.walk start target=\(app.bundleIdentifier ?? "none", privacy: .public) pid=\(pid)")
        walkStart = showsEachMenu ? ProcessInfo.processInfo.systemUptime : nil
        walkTask = Task.detached(priority: .userInitiated) { [weak self] in
            MenuWalker.walk(pid: pid) { found in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.append(found, icon: icon, ticket: ticket) }
                }
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.finish(ticket: ticket) }
            }
        }
    }

    /// The item and the app it belongs to, for the row `id`.
    func entry(for id: ItemID) -> (MenuEntry, NSRunningApplication)? {
        guard let entry = entries[id], let app else { return nil }
        return (entry, app)
    }

    override func show(_ rows: [RootItem], section title: String, keeping kept: ItemID?) {
        super.show(rows, section: title, keeping: kept)
        // "No Results" while the walk runs would be wrong for a menu that has not arrived yet.
        emptyState.isHidden = emptyState.isHidden || loadingBar.isRunning
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        walkTask?.cancel()
    }

    private func append(_ found: [MenuEntry], icon: HelmCore.IconRef, ticket: Int) {
        guard ticket == generation, !found.isEmpty else { return }
        for entry in found {
            var occurrence = 0
            var item = RootItem(menuItem: entry.record, occurrence: occurrence, icon: icon)
            while walked.entries[item.id] != nil {
                occurrence += 1
                item = RootItem(menuItem: entry.record, occurrence: occurrence, icon: icon)
            }
            walked.entries[item.id] = entry
            walked.rows.append(item)
        }
        guard showsEachMenu else { return }
        showWalked()
        results.displayIfNeeded()
        guard let start = walkStart else { return }
        walkStart = nil
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        let target = app?.bundleIdentifier ?? "none"
        Self.perfLog.notice(
            "menu_first_rows_ms=\(elapsed, format: .fixed(precision: 2)) target=\(target, privacy: .public)"
        )
    }

    private func finish(ticket: Int) {
        guard ticket == generation else { return }
        loadingBar.isRunning = false
        showWalked()
        Self.log.notice("menu.walk shown rows=\(self.rows.count)")
    }

    private func showWalked() {
        (rows, entries) = walked
        setItems(rows)
    }
}

extension PanelController {
    /// The app whose menu bar the user saw before the launcher showed. A floating Helm window such as notes can hold
    /// the keyboard while another app owns the menu bar; Helm's own menus are never listed.
    var menuTarget: NSRunningApplication? {
        if case .app(let app) = pasteTarget { return app }
        let front = NSWorkspace.shared.frontmostApplication
        return front?.processIdentifier == getpid() ? nil : front
    }

    func menuItemsScreen(for command: CommandID) -> (any PushedScreen)? {
        guard command == MenuSearchCommand.id else { return nil }
        guard PermissionCenter.isGranted(.accessibility) else {
            let screen = PermissionScreen(command: AllCommands.registry.commands[command], permission: .accessibility)
            screen.onGranted = { [unowned self] in
                popScreen()
                push(makeMenuItemsScreen(), command: command)
            }
            log.notice("menu.search needs accessibility")
            return screen
        }
        return makeMenuItemsScreen()
    }

    /// A hidden panel walks when it shows, once the target is read again.
    private func makeMenuItemsScreen() -> MenuItemsScreen {
        let screen = MenuItemsScreen { [unowned self] in menuTarget }
        screen.results.onSelectionChange = { [unowned self] in selectionChanged() }
        if panel.isVisible { screen.panelWillShow() }
        return screen
    }

    /// The panel hides and hands focus back first, then the item's app takes it, so the item acts on that app's
    /// window. Key repeat and a ↵ held from before the panel showed run nothing.
    func runMenuItem(_ item: RootItem) {
        if let event = NSApp.currentEvent, event.type == .keyDown,
           !AlertKeyGate(shownAt: panel.shownAt).admits(pressedAt: event.timestamp, isRepeat: event.isARepeat) {
            return
        }
        guard let (entry, app) = (navigation.top?.content as? MenuItemsScreen)?.entry(for: item.id) else { return }
        send(.commandRan(closesWindow: true, at: Date()))
        app.activate()
        MenuWalker.press(entry)
    }
}

/// A 1-point line under the header with a gradient that sweeps across it every 1.5 s.
private final class LoadingBar: NSView {
    private static let cycle: CFTimeInterval = 1.5
    private let gradient = CAGradientLayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        layer?.addSublayer(gradient)
        setAccessibilityElement(true)
        setAccessibilityRole(.progressIndicator)
        setAccessibilityIdentifier("helm.loadingBar")
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var isRunning = false {
        didSet {
            guard isRunning != oldValue else { return }
            isHidden = !isRunning
            gradient.removeAllAnimations()
            guard isRunning else { return }
            let sweep = CABasicAnimation(keyPath: "locations")
            sweep.fromValue = [-0.5, -0.25, 0]
            sweep.toValue = [1, 1.25, 1.5]
            sweep.duration = Self.cycle
            sweep.repeatCount = .infinity
            gradient.add(sweep, forKey: "sweep")
        }
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        gradient.colors = [NSColor.clear, Tokens.textSecondary, NSColor.clear].map(\.cgColor)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        CATransaction.commit()
    }
}
