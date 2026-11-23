import AppKit
import HelmCore

extension PanelController {
    private static let restartTimeout: TimeInterval = 10
    nonisolated private static let newWindowKeys = KeyCombo("cmd+n")

    func runAppAction(_ action: Action, on item: RootItem, app: AppRecord) {
        guard let itemAction = ItemAction(rawValue: action.id) else {
            // Any other id is a file of the Open Recent Files submenu.
            let file = URL(fileURLWithPath: String(action.id.dropFirst(ItemAction.recentFilePrefix.count)))
            return openRecentFile(file, in: app)
        }
        let running = app.bundleID.map(NSRunningApplication.runningApplications(withBundleIdentifier:)) ?? []
        let screen = panel.screen?.frame
        let showHUD = { [hud] (text: String) in if let screen { hud.show(text, on: screen) } }
        switch itemAction {
        case .open: open(item, app)
        case .newWindow: newWindow(of: item, app, running: running.first)
        case .openRecent: showRecentFiles(of: app, showHUD: showHUD)
        case .showInFinder, .showPackageContents:
            send(.commandRan(closesWindow: true, at: Date()))
            let url = itemAction == .showInFinder ? app.url : app.url.appendingPathComponent("Contents")
            NSWorkspace.shared.activateFileViewerSelecting([url])
        case .copyPath, .copyName, .copyBundleID:
            let copied = [.copyPath: (app.url.path, "path"), .copyName: (app.displayName, "name")][itemAction]
                ?? (app.bundleID ?? "", "bundle identifier")
            copy(copied.0, hud: "Copied \(copied.1) to clipboard")
        case .hide, .quit, .forceQuit, .restart: manage(itemAction, item, app, running: running, showHUD: showHUD)
        default: runPreferenceAction(itemAction, on: item)
        }
    }

    /// The app-management section: Hide, Quit, Force Quit, and Restart.
    private func manage(
        _ action: ItemAction, _ item: RootItem, _ app: AppRecord, running: [NSRunningApplication],
        showHUD: @escaping (String) -> Void
    ) {
        send(.commandRan(closesWindow: true, at: Date()))
        // ⌘K lists these while the app runs, and it can quit before one of them runs.
        guard !running.isEmpty else { return showHUD("\(app.displayName) is not running") }
        guard action != .restart else { return restart(item, app, running: running, showHUD: showHUD) }
        if let message = Self.stop(running, by: action, name: app.displayName) { showHUD(message) }
    }

    /// Hides, quits, or force quits every instance, and returns the HUD; a hide that works shows none.
    private static func stop(_ running: [NSRunningApplication], by action: ItemAction, name: String) -> String? {
        switch action {
        case .hide: running.allSatisfy { $0.hide() } ? nil : "Failed hiding \(name)"
        case .quit: running.allSatisfy { $0.terminate() } ? "Quit \(name)" : "Failed quitting \(name)"
        default: running.allSatisfy { $0.forceTerminate() } ? "Force quit \(name)" : "Failed force quitting \(name)"
        }
    }

    /// Opens ⌘K at the submenu of the app's recent files, which are read only now.
    private func showRecentFiles(of app: AppRecord, showHUD: (String) -> Void) {
        let files = app.bundleID.map { RecentDocuments.urls(for: $0) } ?? []
        guard !files.isEmpty else { return showHUD("No Recent Files") }
        if !actionPanel.isVisible { openActionPanel() }
        actionList.run(ItemAction.recentFilesMenu(files))
    }

    private func openRecentFile(_ file: URL, in app: AppRecord) {
        send(.commandRan(closesWindow: true, at: Date()))
        Task { [log] in
            do {
                _ = try await NSWorkspace.shared.open([file], withApplicationAt: app.url, configuration: .init())
            } catch {
                log.reportError("app.recent_file failed: \(error, privacy: .public)")
            }
        }
    }

    /// A running app gets the item of its menu bar that ⌘N runs, as pressing ⌘N in it would; an app that is not
    /// running opens, which shows its first window.
    private func newWindow(of item: RootItem, _ app: AppRecord, running: NSRunningApplication?) {
        let screen = panel.screen?.frame
        send(.commandRan(closesWindow: true, at: Date()))
        guard let running else { return open(item, app, recordsVisit: false) }
        guard PermissionCenter.isGranted(.accessibility) else {
            log.notice("app.new_window needs accessibility")
            if let screen { hud.show("Helm Needs Accessibility Access", on: screen) }
            return
        }
        running.activate()
        let pid = running.processIdentifier
        Task.detached { [log] in
            var target: MenuEntry?
            MenuWalker.walk(pid: pid) { entries in
                target = target ?? entries.first { $0.record.shortcut?.combo == Self.newWindowKeys }
            }
            guard let target else {
                log.reportError("app.new_window no menu item pid=\(pid)")
                if let screen { await MainActor.run { self.hud.show("No New Window Command", on: screen) } }
                return
            }
            MenuWalker.press(target)
        }
    }

    /// Quits the app, waits for it to end, then opens it again.
    private func restart(
        _ item: RootItem, _ app: AppRecord, running: [NSRunningApplication], showHUD: @escaping (String) -> Void
    ) {
        running.forEach { $0.terminate() }
        let deadline = ProcessInfo.processInfo.systemUptime + Self.restartTimeout
        Task { [weak self, log] in
            while running.contains(where: { !$0.isTerminated }) {
                guard ProcessInfo.processInfo.systemUptime < deadline else {
                    log.reportError("app.restart did not quit count=\(running.count)")
                    return showHUD("Failed restarting \(app.displayName)")
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            self?.open(item, app, recordsVisit: false)
            showHUD("Restarted \(app.displayName)")
        }
    }
}
