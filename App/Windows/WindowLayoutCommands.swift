import AppKit
import ErrorReports
import HelmCore

enum WindowLayoutCommands {
    static let create = CommandID("helm.create-window-layout")
    static let saveCurrent = CommandID("helm.save-current-layout")
    private static let waitForWindow: TimeInterval = 5
    private static let pollInterval: Duration = .milliseconds(100)

    static let table = [
        Command(
            id: create, title: "Create Window Layout", subtitle: "Window Management",
            icon: .tile(symbol: "rectangle.3.group", group: .windows), keywords: ["save layout"]
        ),
        Command(
            id: saveCurrent, title: "Save Current Layout", subtitle: "Window Management",
            icon: .tile(symbol: "rectangle.3.group", group: .windows),
            keywords: ["capture", "snapshot", "save layout", "current windows"]
        )
    ]

    /// The windows of other apps on screen, front first, read from the window server, so it needs no permission.
    @MainActor static var shownWindows: [WindowLayout.ShownWindow] {
        let flip = NSScreen.screens.first?.frame.height ?? 0
        let own = getpid()
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return (info as? [[String: Any]] ?? []).compactMap { window in
            guard (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, pid != own,
                  let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
                  let bundleID = app.bundleIdentifier,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            let cocoa = CGRect(x: frame.minX, y: flip - frame.maxY, width: frame.width, height: frame.height)
            return WindowLayout.ShownWindow(bundleID: bundleID, appName: app.localizedName ?? bundleID, frame: cocoa)
        }
    }

    /// The connected displays, each by its CoreGraphics UUID.
    @MainActor static var displays: [Display] {
        NSScreen.screens.compactMap { screen in
            let key = NSDeviceDescriptionKey("NSScreenNumber")
            guard let number = screen.deviceDescription[key] as? CGDirectDisplayID,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue(),
                  let text = CFUUIDCreateString(nil, uuid) as String? else { return nil }
            return Display(ref: DisplayRef(uuid: text, name: screen.localizedName), visibleFrame: screen.visibleFrame)
        }
    }

    /// A place option's value: the display's UUID and the region.
    fileprivate static func place(_ region: WindowCommand, on display: DisplayRef) -> String {
        "\(display.uuid)|\(region.rawValue)"
    }

    fileprivate static func region(of place: String) -> (uuid: String, region: WindowCommand)? {
        let parts = place.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2, let region = WindowCommand(rawValue: parts[1]) else { return nil }
        return (parts[0], region)
    }

    /// The app that runs `bundleID`, launched in the background when it is not running; nil when it is not installed.
    @MainActor static func running(_ bundleID: String) async -> NSRunningApplication? {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first { return app }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        return try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }

    /// The app's focused window, once it reports one, within `waitForWindow`.
    @MainActor static func window(of app: NSRunningApplication) async -> AXWindow? {
        app.unhide()
        let deadline = ProcessInfo.processInfo.systemUptime + waitForWindow
        while true {
            if let window = AXWindow(focusedIn: app.processIdentifier) { return window }
            guard ProcessInfo.processInfo.systemUptime < deadline else { return nil }
            try? await Task.sleep(for: pollInterval)
        }
    }
}

extension PanelController {
    var windowLayoutRootItems: [RootItem] {
        windowLayouts.all.map(RootItem.init(layout:))
    }

    func windowLayoutScreen(for command: CommandID) -> (any PushedScreen)? {
        switch command {
        case WindowLayoutCommands.create: makeWindowLayoutForm(editing: nil)
        case WindowLayoutCommands.saveCurrent:
            makeWindowLayoutForm(editing: nil, draft: WindowLayout.entries(
                capturing: WindowLayoutCommands.shownWindows, displays: WindowLayoutCommands.displays
            ))
        default: nil
        }
    }

    func runWindowLayoutAction(_ action: Action, on item: RootItem, id: WindowLayoutID) {
        guard let itemAction = ItemAction(rawValue: action.id), let layout = windowLayouts[id] else { return }
        switch itemAction {
        case .open:
            closeActionPanel()
            let term = rootSearchTerm
            _ = applyWindowLayout(layout, byHotkey: false)
            recordVisit(item.id, term: term)
        case .edit:
            closeActionPanel()
            push(makeWindowLayoutForm(editing: layout), command: WindowLayoutCommands.create)
        case .delete:
            closeActionPanel()
            confirmDelete(layout)
        default:
            runPreferenceAction(itemAction, on: item)
        }
    }

    // MARK: Editor

    /// A new layout starts from `draft`, the entries Save Current Layout reads from the screen.
    private func makeWindowLayoutForm(
        editing layout: WindowLayout?, draft: [WindowLayout.Entry] = []
    ) -> FormScreenController {
        let entries = layout?.entries ?? draft
        let displays = WindowLayoutCommands.displays
        let appOptions = layoutAppOptions(keeping: entries)
        let placeOptions = layoutPlaceOptions(displays: displays, keeping: entries)
        var fields: [FormModel.Field] = [
            .init(id: "name", title: "Name", kind: .text(placeholder: "Layout name"), isRequired: true,
                  value: layout?.name ?? "")
        ]
        for index in 0..<WindowLayout.maxEntries {
            let entry = index < entries.count ? entries[index] : nil
            let place = entry.map { WindowLayoutCommands.place($0.region, on: $0.display) }
            fields.append(.init(
                id: "app\(index)", title: "Window \(index + 1)", kind: .dropdown(appOptions),
                value: entry?.bundleID ?? ""
            ))
            fields.append(.init(
                id: "place\(index)", title: "Window \(index + 1) Position", kind: .dropdown(placeOptions),
                sharesRow: true, value: place ?? placeOptions.first?.value ?? ""
            ))
        }
        let form = FormScreenController(
            title: layout == nil ? "Create Window Layout" : "Edit Window Layout",
            icon: .tile(symbol: "rectangle.3.group", group: .windows), submitTitle: "Save Window Layout",
            model: FormModel(fields: fields)
        )
        let preview = LayoutPreviewView()
        let names = Dictionary(appOptions.map { ($0.value, $0.title) }, uniquingKeysWith: { first, _ in first })
        let showPreview = { [unowned self] (model: FormModel) in
            let entries = layoutEntries(from: model, names: names)
            let tiles = entries.compactMap { entry -> LayoutPreviewView.Tile? in
                guard let frame = entry.frame(among: displays) else { return nil }
                let title = "\(entry.appName) \(WindowManagementCommands.title(of: entry.region))"
                return LayoutPreviewView.Tile(frame: frame, icon: appIcon(entry.bundleID), title: title)
            }
            preview.show(displays: displays.map(\.visibleFrame), tiles: tiles)
        }
        showPreview(FormModel(fields: fields))
        form.accessory = preview
        form.onPick = showPreview
        form.onSubmit = { [unowned self, unowned form] model in
            saveWindowLayout(model, names: names, editing: layout?.id, form: form)
        }
        form.onEscape = { [unowned self] in escape(searchHasText: false) }
        return form
    }

    /// "None" leaves the row out; then running apps, then the other installed apps, each A to Z.
    private func layoutAppOptions(keeping entries: [WindowLayout.Entry]) -> [FormModel.Option] {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        let installed = apps.compactMap { item -> FormModel.Option? in
            guard case .application(let app) = item.kind, let bundleID = app.bundleID else { return nil }
            return FormModel.Option(
                title: app.displayName, value: bundleID, icon: .file(app.url), group: running.contains(bundleID) ? 1 : 2
            )
        }.sorted { ($0.group, $0.title.lowercased()) < ($1.group, $1.title.lowercased()) }
        var seen = Set(installed.map(\.value))
        let missing = entries.filter { seen.insert($0.bundleID).inserted }
            .map { FormModel.Option(title: $0.appName, value: $0.bundleID, group: 3) }
        return [FormModel.Option(title: "None", value: "")] + installed + missing
    }

    /// Every region on every connected display, grouped by display, and the display of a saved entry that is not
    /// connected, so editing keeps it.
    private func layoutPlaceOptions(displays: [Display], keeping entries: [WindowLayout.Entry]) -> [FormModel.Option] {
        var refs = displays.map(\.ref)
        for entry in entries where !refs.contains(where: { $0.uuid == entry.display.uuid }) {
            refs.append(entry.display)
        }
        return refs.enumerated().flatMap { group, display in
            WindowLayout.regions.map { region in
                let title = WindowManagementCommands.title(of: region)
                return FormModel.Option(
                    title: refs.count > 1 ? "\(title) · \(display.name)" : title,
                    value: WindowLayoutCommands.place(region, on: display), icon: .window(region), group: group
                )
            }
        }
    }

    private func layoutEntries(from model: FormModel, names: [String: String]) -> [WindowLayout.Entry] {
        let displays = WindowLayoutCommands.displays.map(\.ref)
        return (0..<WindowLayout.maxEntries).compactMap { index in
            let bundleID = model["app\(index)"]
            guard !bundleID.isEmpty, let place = WindowLayoutCommands.region(of: model["place\(index)"]) else {
                return nil
            }
            let display = displays.first { $0.uuid == place.uuid }
                ?? windowLayouts.all.flatMap(\.entries).first { $0.display.uuid == place.uuid }?.display
            guard let display else { return nil }
            return WindowLayout.Entry(
                bundleID: bundleID, appName: names[bundleID] ?? bundleID, region: place.region, display: display
            )
        }
    }

    private func appIcon(_ bundleID: String) -> NSImage {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return NSWorkspace.shared.icon(for: .applicationBundle)
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private func saveWindowLayout(
        _ model: FormModel, names: [String: String], editing id: WindowLayoutID?, form: FormScreenController
    ) {
        let name = model["name"].trimmingCharacters(in: .whitespaces)
        let entries = layoutEntries(from: model, names: names)
        guard !entries.isEmpty else {
            form.showError("Pick at least one app", for: "app0")
            return
        }
        if let id, windowLayouts[id] == nil {
            log.reportError("layout.save missing id=\(id.raw, privacy: .public)")
            popScreen()
            toast.show("Window Layout No Longer Exists", style: .failure)
            return
        }
        let saved: WindowLayout
        do {
            if let id, var layout = windowLayouts[id] {
                layout.name = name
                layout.entries = entries
                try windowLayouts.update(layout)
                saved = layout
            } else {
                saved = try windowLayouts.insert(name: name, entries: entries)
            }
        } catch {
            log.reportError("layout.save failed: \(error, privacy: .public)")
            toast.show("Failed to Save Window Layout", style: .failure)
            return
        }
        log.notice("layout.saved id=\(saved.id.raw, privacy: .public) entries=\(saved.entries.count)")
        windowLayoutsChanged(keeping: saved.itemID)
        if id == nil {
            popToRoot()
            toast.show("Created Window Layout", style: .success)
        } else {
            popScreen()
            toast.show("Saved Window Layout", style: .success)
        }
    }

    private func confirmDelete(_ layout: WindowLayout) {
        confirmAlert.onCancel = { [unowned self] in dismissAlert() }
        confirmAlert.onConfirm = { [unowned self] in
            dismissAlert()
            delete(layout)
        }
        confirmAlert.show(
            title: "Delete Window Layout", message: "Are you sure you want to delete “\(layout.name)”?",
            confirmTitle: "Delete", over: panel
        )
    }

    private func delete(_ layout: WindowLayout) {
        do {
            try windowLayouts.delete(layout.id)
            try preferences.remove(layout.itemID)
        } catch {
            log.reportError("layout.delete failed: \(error, privacy: .public)")
            toast.show("Failed to Delete Window Layout", style: .failure)
            return
        }
        forgetFrecency(layout.itemID)
        registerItemHotkeys()
        windowLayoutsChanged()
        toast.show("Deleted Window Layout", style: .success)
        log.notice("layout.deleted id=\(layout.id.raw, privacy: .public)")
    }

    private func windowLayoutsChanged(keeping kept: ItemID? = nil) {
        rebuildItems()
        if navigation.top == nil { showResults(keeping: kept) }
        selectionChanged()
    }

    // MARK: Apply

    /// Returns whether it pushed the permission screen.
    func applyWindowLayout(_ layout: WindowLayout, byHotkey: Bool) -> Bool {
        guard PermissionCenter.isGranted(.accessibility) else {
            let screen = PermissionScreen(command: nil, permission: .accessibility)
            screen.onGranted = { [unowned self] in
                popScreen()
                _ = applyWindowLayout(layout, byHotkey: byHotkey)
            }
            log.notice("layout.apply needs accessibility id=\(layout.id.raw, privacy: .public)")
            push(screen, command: WindowLayoutCommands.create, byHotkey: byHotkey)
            return true
        }
        send(.commandRan(closesWindow: true, at: Date()))
        Task { await place(layout) }
        return false
    }

    /// Launches the apps that are not running first, then places each entry in list order through the same frame
    /// path as a window command, and raises them last to first so the first entry ends in front.
    private func place(_ layout: WindowLayout) async {
        let start = ProcessInfo.processInfo.systemUptime
        let displays = WindowLayoutCommands.displays
        var apps: [String: NSRunningApplication] = [:]
        for bundleID in Set(layout.entries.map(\.bundleID)) {
            apps[bundleID] = await WindowLayoutCommands.running(bundleID)
        }
        var problems: [LayoutProblem] = []
        var placed: [(app: NSRunningApplication, window: AXWindow)] = []
        for entry in layout.entries {
            guard let app = apps[entry.bundleID] else {
                problems.append(.appNotInstalled(entry.appName))
                continue
            }
            guard let frame = entry.frame(among: displays) else {
                problems.append(.displayNotConnected(entry.display.name))
                continue
            }
            // shortcut: two entries of one app both move its focused window; per-window entries wait for a request.
            guard let window = await WindowLayoutCommands.window(of: app) else {
                problems.append(.noWindow(entry.appName))
                continue
            }
            guard window.setFrame(frame) else {
                problems.append(.couldNotMove(entry.appName))
                continue
            }
            window.place(given: frame, screens: NSScreen.screens.map(\.visibleFrame))
            placed.append((app, window))
        }
        // Through Accessibility, as Switch Windows raises, because macOS may refuse `activate()` from an app that is
        // not active, and the panel never activates Helm.
        for (app, window) in placed.reversed() {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetAttributeValue(element, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        }
        let summary = LayoutProblem.summary(problems)
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        log.notice("""
            layout.applied id=\(layout.id.raw, privacy: .public) placed=\(placed.count) \
            result=\(summary, privacy: .public)
            """)
        perfLog.notice("layout_apply_ms=\(elapsed, format: .fixed(precision: 2))")
        if let screen = NSScreen.main?.frame { hud.show(summary, on: screen) }
    }
}
