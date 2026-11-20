import AppKit
import HelmCore

extension AppDelegate {
    @objc func showOnboarding(_ sender: Any?) {
        onboardingWindow?.showWelcome()
        let notesItem = ItemID("cmd:\(NotesHotkey.toggleNotes.raw)")
        let controller = onboardingWindow ?? OnboardingWindowController(
            hotkey: { [unowned self] in hotkeyCenter?.current },
            notesHotkey: panelController?.itemPreferences[notesItem]?.hotkey,
            setHotkey: { [unowned self] combo in save(hotkey: combo) },
            onClose: { [unowned self] skipped in
                onboardingWindow = nil
                if skipped != nil { save(false, for: .showOnboarding) }
                windowClosed("onboarding")
                appLog.notice("onboarding.closed skipped=\(skipped.map(String.init) ?? "quit", privacy: .public)")
            }
        )
        onboardingWindow = controller
        present(controller, as: "onboarding")
    }

    /// Shows Settings or onboarding in front with the launcher hidden. Helm stays `.accessory`, because switching the
    /// policy back on close slides the whole menu bar.
    func present(_ controller: NSWindowController, as name: String) {
        rememberAppBeforeWindow()
        panelController?.closeForHelmWindow()
        controller.showWindow(nil)
        // AppKit counts Helm active until the hidden launcher hands focus back, and until then it sends no
        // activation. Plain `activate()` then defers to the app the user was in, so the window would open behind it.
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            controller.window?.makeKeyAndOrderFront(nil)
            // AppKit focuses the hotkey recorder, which would record ⌘W and ⌘Q instead of closing the window.
            controller.window?.makeFirstResponder(nil)
        }
        appLog.notice("\(name, privacy: .public).shown")
    }

    func rememberAppBeforeWindow() {
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid() else { return }
        appBeforeWindow = front
    }

    /// Drops the closed window's policy token, if it had one, and hands the keyboard on when that window had it: to
    /// the frontmost Helm window still open, else to the app the user came from, or the next app if that one quit.
    /// Dropping to `.accessory` makes macOS deactivate Helm, so a Settings window left behind AI Chat would otherwise
    /// lose the keyboard to another app.
    func windowClosed(_ name: String) {
        let hadKeyboard = NSApp.isActive
        policy.update { $0.close(name) }
        DispatchQueue.main.async { [self] in
            guard hadKeyboard else { return }
            if let window = nextHelmWindow() {
                NSApp.activate(ignoringOtherApps: true)
                window.makeKeyAndOrderFront(nil)
                appLog.notice("focus.kept window=\(window.title, privacy: .public)")
                return
            }
            guard NSApp.keyWindow == nil else { return }
            // The app the user came from may have quit while the window was open; Helm, with no window, must not keep
            // the keyboard and the menu bar.
            guard let app = [appBeforeWindow, nextAppInWindowOrder()].lazy.compactMap(\.self).first(where: {
                $0.activate()
            }) else { return }
            appLog.notice("focus.returned app=\(app.bundleIdentifier ?? "none", privacy: .public)")
        }
    }

    /// The app owning the frontmost normal window of another app, else Finder.
    private func nextAppInWindowOrder() -> NSRunningApplication? {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        let pid = windows.lazy
            .filter { $0[kCGWindowLayer as String] as? Int == 0 }
            .compactMap { $0[kCGWindowOwnerPID as String] as? pid_t }
            .first { $0 != getpid() }
        return pid.flatMap(NSRunningApplication.init(processIdentifier:))
            ?? NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first
    }

    /// The front one of Settings, onboarding, AI Chat, and the notes window, in on-screen order.
    private func nextHelmWindow() -> NSWindow? {
        let windows = [settingsWindow?.window, onboardingWindow?.window, aiChatWindow?.window]
        return (NSWindow.windowNumbers(options: []) ?? [])
            .lazy
            .compactMap { NSApp.window(withWindowNumber: $0.intValue) }
            .first { $0 is NotesPanel || windows.contains($0) }
    }
}

extension PanelController {
    func showOnboarding() {
        NSApp.sendAction(#selector(AppDelegate.showOnboarding(_:)), to: nil, from: nil)
    }
}
