import AppKit
import HelmCore
import os

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let appLog = Logger(subsystem: "com.aljan.helm", category: "app")
    private let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private let policy = ActivationPolicy()
    private let statusItem = StatusItemController()
    private var panelController: PanelController?
    private var hotkeyCenter: HotkeyCenter?
    private var settings: SettingsStore?
    private var settingsWindow: SettingsWindowController?
    private var appearanceObservation: NSKeyValueObservation?

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let bundleIdentifier = Bundle.main.bundleIdentifier ?? "com.aljan.helm"
        exitIfAlreadyRunning(bundleIdentifier)
        let environment = ProcessInfo.processInfo.environment
        let frecencyStore: FrecencyRepository
        let frecency: [ItemID: FrecencyRecord]
        let settings: SettingsStore
        do {
            let dataDirectory = try DataDirectory.resolve(environment: environment, bundleIdentifier: bundleIdentifier)
            let database = try HelmDatabase.open(in: dataDirectory)
            frecencyStore = FrecencyRepository(database)
            frecency = try frecencyStore.all()
            settings = try SettingsStore(database)
        } catch {
            exitWithFault("data directory failed: \(error.localizedDescription)")
        }
        NSApp.mainMenu = MainMenu.make()
        appLog.notice("""
            permissions accessibility=\(AXIsProcessTrusted()) \
            input_monitoring=\(CGPreflightListenEventAccess()) \
            screen_recording=\(CGPreflightScreenCaptureAccess())
            """)
        do {
            try Tokens.registerFonts()
        } catch {
            exitWithFault("font registration failed: \(error.localizedDescription)")
        }
        let controller = PanelController(
            frecencyStore: frecencyStore, frecency: frecency, settings: settings, policy: policy
        )
        let hotkeyRegistered = startHotkey(for: controller, settings: settings, environment: environment)
        panelController = controller
        self.settings = settings
        // With no working hotkey, the menu bar item is the way into Settings to pick another one.
        statusItem.isShown = !hotkeyRegistered || settings.value(.showMenuBarIcon)
        appearanceObservation = Tokens.logAppearanceChanges(to: appLog)
        perfLog.notice("""
            launcher.ready launcher_ready_ms=\(Self.millisecondsSinceProcessStart()) \
            hotkey=\(self.hotkeyCenter?.current?.description ?? "none", privacy: .public)
            """)
    }

    /// Returns false when the hotkey failed to register, so Helm runs on without one.
    private func startHotkey(
        for controller: PanelController, settings: SettingsStore, environment: [String: String]
    ) -> Bool {
        let hotkey: KeyCombo?
        do {
            hotkey = try settings.launcherHotkey(environment: environment)
        } catch {
            exitWithFault("HELM_LAUNCHER_HOTKEY \(error.text) is not a key combination like ctrl+opt+cmd+f19")
        }
        let center: HotkeyCenter
        do {
            center = try HotkeyCenter { controller.hotkeyPressed() }
        } catch {
            exitWithFault("hotkey handler failed to install: \(error)")
        }
        hotkeyCenter = center
        do {
            try center.register(hotkey)
        } catch {
            appLog.error("hotkey \(hotkey?.description ?? "none", privacy: .public) failed to register: \(error)")
            return false
        }
        return true
    }

    private func exitIfAlreadyRunning(_ bundleIdentifier: String) {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .filter { $0.processIdentifier != ownPID }
        guard others.isEmpty else {
            appLog.notice("already running, exiting")
            exit(0)
        }
    }

    /// Opening Helm.app again shows the launcher: the way back in with no hotkey and no menu bar icon. While
    /// Settings shows, it brings Settings forward instead, as a Dock click on any app does.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if flag, settingsWindow != nil {
            openSettings(nil)
            return false
        }
        panelController?.open()
        return false
    }

    @objc func openLauncher(_ sender: Any?) {
        panelController?.open()
    }

    @objc func openSettings(_ sender: Any?) {
        guard let controller = settingsWindow ?? makeSettingsWindow() else { return }
        settingsWindow = controller
        policy.update { $0.open("settings") }
        panelController?.close()
        controller.showWindow(nil)
        // AppKit counts Helm active until the hidden launcher hands focus back, and until then it sends no
        // activation. Plain `activate()` then defers to the app the user was in, so Settings would open behind it.
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            controller.window?.makeKeyAndOrderFront(nil)
        }
        appLog.notice("settings.shown")
    }

    private func makeSettingsWindow() -> SettingsWindowController? {
        guard let settings else { return nil }
        let page = GeneralPage(
            hotkey: hotkeyCenter?.current,
            setHotkey: { [unowned self] combo in save(hotkey: combo) },
            setShowMenuBarIcon: { [unowned self] isOn in
                save(isOn, for: .showMenuBarIcon)
                statusItem.isShown = isOn
            },
            setPopToRootTimeout: { [unowned self] seconds in save(seconds, for: .popToRootTimeout) },
            showMenuBarIcon: settings.value(.showMenuBarIcon),
            popToRootTimeout: settings.value(.popToRootTimeout)
        )
        return SettingsWindowController(page: page) { [unowned self] in
            settingsWindow = nil
            policy.update { $0.close("settings") }
            appLog.notice("settings.closed")
        }
    }

    private func save(hotkey combo: KeyCombo?) -> Bool {
        do {
            try hotkeyCenter?.register(combo)
        } catch {
            appLog.error("hotkey \(combo?.description ?? "none", privacy: .public) failed to register: \(error)")
            return false
        }
        save(combo, for: .launcherHotkey)
        appLog.notice("hotkey.registered \(combo?.description ?? "none", privacy: .public)")
        return true
    }

    private func save<Value>(_ value: Value, for key: SettingKey<Value>) {
        do {
            try settings?.set(value, for: key)
        } catch {
            appLog.error("setting \(key.name, privacy: .public) failed to save: \(error)")
        }
    }

    private func exitWithFault(_ message: String) -> Never {
        appLog.fault("\(message, privacy: .public)")
        exit(1)
    }

    private static func millisecondsSinceProcessStart() -> Int {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return -1 }
        let start = info.kp_proc.p_un.__p_starttime
        let started = Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
        return Int((Date().timeIntervalSince1970 - started) * 1000)
    }
}
