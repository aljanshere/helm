import AppKit
import HelmCore
import os
import SwiftUI

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let appLog = Logger(subsystem: "com.aljan.helm", category: "app")
    private let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    let statusItem = StatusItemController()
    private(set) var panelController: PanelController?
    private(set) var notes: NotesController?
    private(set) var hotkeyCenter: HotkeyCenter?
    private var settings: SettingsStore?
    var settingsWindow: SettingsWindowController?
    var onboardingWindow: OnboardingWindowController?
    var appBeforeWindow: NSRunningApplication?
    private var chats: ChatRepository?
    private var keychain: KeychainStore?
    var aiChatWindow: AIChatWindowController?
    private var appearanceObservation: NSKeyValueObservation?
    private var currency: CurrencyRatesRepository?
    private var currencyRefresh: Task<Void, Never>?
    private var currencyTimer: Timer?
    private let eventTaps = EventTapThread()
    private lazy var hyperKey = HyperKeyController(thread: eventTaps)
    lazy var mouseScroll = MouseScrollController(thread: eventTaps)
    private var keywordMonitor: KeywordMonitor?
    private(set) var clipboardHistory: ClipboardHistory?

    static func main() {
        let app = HelmApplication.shared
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
        let preferences: PreferencesRepository
        let quicklinks: QuicklinksRepository, windowLayouts: WindowLayoutsRepository
        let snippets: SnippetsRepository
        do {
            let dataDirectory = try resolveDataDirectory(environment: environment, bundleIdentifier: bundleIdentifier)
            let database = try HelmDatabase.open(in: dataDirectory)
            frecencyStore = FrecencyRepository(database)
            frecency = try frecencyStore.all()
            settings = try SettingsStore(database)
            preferences = try PreferencesRepository(database)
            (quicklinks, windowLayouts) = try (QuicklinksRepository(database), WindowLayoutsRepository(database))
            snippets = try SnippetsRepository(database)
            currency = try CurrencyRatesRepository(database)
            notes = try NotesController(dataDirectory: dataDirectory)
            chats = try ChatRepository(database)
            clipboardHistory = ClipboardHistory(database: database, dataDirectory: dataDirectory, settings: settings)
        } catch {
            exitWithFault("data directory failed: \(error, privacy: .public)")
        }
        NSApp.mainMenu = MainMenu.make()
        logPermissions()
        registerFonts()
        let center = makeHotkeyCenter()
        // The launcher registers before the item hotkeys, so it keeps its keys if an item holds the same ones.
        let hotkeyRegistered = startHotkey(center, settings: settings, environment: environment)
        panelController = PanelController(
            frecencyStore: frecencyStore, frecency: frecency, preferences: preferences, quicklinks: quicklinks,
            windowLayouts: windowLayouts, snippets: snippets, hotkeys: center, settings: settings,
            clipboard: clipboardHistory?.repository
        )
        keychain = KeychainStore(service: bundleIdentifier)
        WindowManagementCommands.forgetWindowsOfQuitApps()
        startCurrency()
        self.settings = settings
        connectNotes()
        panelController?.onOpenSettings = { [unowned self] in openSettings($0) }
        panelController?.aiChat = { [unowned self] in aiChat() }
        startEventTaps(settings, environment: environment)
        startKeyServices(snippets, settings: settings)
        // With no working hotkey, the menu bar item is the way into Settings to pick another one.
        statusItem.isShown = !hotkeyRegistered || settings.value(.showMenuBarIcon)
        appearanceObservation = Tokens.logAppearanceChanges(to: appLog)
        logLauncherReady()
        warmEmoji()
        // Verify lanes start from new data folders, so helmctl sets the variable unless a lane checks onboarding.
        if settings.value(.showOnboarding), environment["HELM_SKIP_ONBOARDING"] != "1" { showOnboarding(nil) }
    }

    private func makeHotkeyCenter() -> HotkeyCenter {
        let center: HotkeyCenter
        do {
            center = try HotkeyCenter { [unowned self] target in
                // A Helm window shown under the loupe would be the next click's sample.
                guard !ColorCommands.loupeHoldsHotkeys() else {
                    appLog.notice("hotkey.ignored during color sampler")
                    return
                }
                switch target {
                case .launcher:
                    if let onboarding = onboardingWindow, onboarding.finishesOnHotkey {
                        onboarding.finish()
                    } else {
                        panelController?.hotkeyPressed()
                    }
                case .popToRoot: panelController?.send(.popToRootRequested)
                case .item(let item): panelController?.launch(item)
                }
            }
        } catch {
            exitWithFault("hotkey handler failed to install: \(error)")
        }
        hotkeyCenter = center
        RecorderField.onRecordingChange = { center.setPaused($0) }
        return center
    }

    /// Returns false when the hotkey failed to register, so Helm runs on without one.
    private func startHotkey(_ center: HotkeyCenter, settings: SettingsStore, environment: [String: String]) -> Bool {
        let hotkey: KeyCombo?
        do {
            hotkey = try settings.launcherHotkey(environment: environment)
        } catch {
            exitWithFault("""
                HELM_LAUNCHER_HOTKEY \(error.text, privacy: .public) is not a key combination like ctrl+opt+cmd+f19
                """)
        }
        do {
            try center.register(hotkey)
        } catch {
            appLog.reportError("hotkey \(hotkey?.description ?? "none", privacy: .public) failed to register: \(error)")
            return false
        }
        return true
    }

    private func startCurrency() {
        panelController?.search.rates = currency?.rates
        // After a failed fetch, each panel show retries, and the repository holds retries to one an hour.
        panelController?.onShow = { [unowned self] in refreshCurrency() }
        refreshCurrency()
    }

    /// Single-flight: a refresh asked for while one runs is dropped, so two fetches never overlap.
    private func refreshCurrency() {
        guard currencyRefresh == nil, let currency else { return }
        currencyRefresh = Task {
            do {
                try await currency.refreshIfDue(with: CurrencyRatesFetcher())
                panelController?.search.rates = currency.rates
            } catch {
                appLog.reportError("\(error, privacy: .public)")
            }
            currencyRefresh = nil
            scheduleCurrencyRefresh()
        }
    }

    /// One timer fires when the cached rates turn a day old, or a day after a failed fetch, so idle Helm
    /// wakes at most once a day.
    private func scheduleCurrencyRefresh() {
        let now = Date()
        let due = currency?.rates.map { $0.fetchedAt.addingTimeInterval(86_400) } ?? now
        let fireDate = due > now ? due : now.addingTimeInterval(86_400)
        currencyTimer?.invalidate()
        let timer = Timer(fire: fireDate, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshCurrency() }
        }
        timer.tolerance = 3600
        RunLoop.main.add(timer, forMode: .common)
        currencyTimer = timer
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

    /// A Caps Lock left mapped to F18 with no tap to read it would do nothing. Stopping the reply terminates a
    /// running Claude Code process, which would otherwise outlive Helm.
    func applicationWillTerminate(_ notification: Notification) {
        if !DesktopTestBuild.isActive { hyperKey.apply(enabled: false, includeShift: false) }
        mouseScroll.apply(ScrollSettings())
        aiChatWindow?.stopReply()
    }

    @objc func openLauncher(_ sender: Any?) {
        panelController?.open()
    }

    /// A `SettingsPage` sender, from root search, opens that page, and AI Chat's Open AI Settings action opens the
    /// AI page; otherwise Settings shows the page it showed last.
    @objc func openSettings(_ sender: Any?) {
        guard panelController?.refusedOnDesktop("open", on: .command(SettingsPage.openID)) != true,
              let controller = settingsWindow ?? makeSettingsWindow() else { return }
        settingsWindow = controller
        if let page = sender as? SettingsPage { controller.show(page) }
        if sender is AIChatWindowController { controller.show(.aiChat) }
        present(controller, as: "settings")
    }

    private func makeSettingsWindow() -> SettingsWindowController? {
        guard let settings, let panelController, keychain != nil, let clipboardHistory else { return nil }
        return SettingsWindowController { [unowned self] page in
            switch page {
            case .general: AnyView(makeGeneralPage(settings))
            case .commands: AnyView(CommandsPage(panelController))
            case .hyperKey: AnyView(makeHyperKeyPage(settings))
            case .mouseScrolling: AnyView(makeMouseScrollingPage(settings))
            case .permissions: AnyView(PermissionsPage())
            case .aiChat: AnyView(makeAIPage())
            case .clipboard: AnyView(clipboardHistory.makePage())
            case .snippets: AnyView(makeSnippetsPage(settings))
            }
        } onClose: { [unowned self] in
            settingsWindow = nil
            windowClosed()
            appLog.notice("settings.closed")
        }
    }

    /// Returns why the hotkey was refused, or nil once it is registered and saved.
    func save(hotkey combo: KeyCombo?) -> String? {
        if let combo, let refusal = HotkeyRefusal(
            combo, helmOwner: panelController?.itemTitle(holding: combo), systemShortcuts: SystemShortcuts.enabled()
        ) {
            appLog.notice("hotkey.refused \(combo.description, privacy: .public): \(refusal.message, privacy: .public)")
            return refusal.message
        }
        do {
            try hotkeyCenter?.register(combo)
        } catch {
            appLog.reportError("hotkey \(combo?.description ?? "none", privacy: .public) failed to register: \(error)")
            return combo.map { HotkeyRefusal.notAllowed($0).message }
        }
        save(combo, for: .launcherHotkey)
        appLog.notice("hotkey.registered \(combo?.description ?? "none", privacy: .public)")
        return nil
    }

    func save<Value>(_ value: Value, for key: SettingKey<Value>) {
        do {
            try settings?.set(value, for: key)
        } catch {
            appLog.reportError("setting \(key.name, privacy: .public) failed to save: \(error)")
        }
    }
}

extension AppDelegate {
    private func exitIfAlreadyRunning(_ bundleIdentifier: String) {
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        guard others.isEmpty else {
            appLog.notice("already running, exiting")
            exit(0)
        }
    }

    private func logLauncherReady() {
        perfLog.notice("""
            launcher.ready launcher_ready_ms=\(Self.millisecondsSinceProcessStart()) \
            hotkey=\(self.hotkeyCenter?.current?.description ?? "none", privacy: .public)
            """)
    }

    /// Loads the emoji index and draws one emoji, so the first grid open waits on neither the JSON nor the font.
    private func warmEmoji() {
        Task.detached(priority: .utility) { _ = EmojiCommands.index }
        let image = NSImage(size: NSSize(width: 40, height: 40), flipped: false) { rect in
            NSAttributedString(string: "😀", attributes: [.font: NSFont.systemFont(ofSize: 32)]).draw(in: rect)
            return true
        }
        _ = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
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

    private func logPermissions() {
        appLog.notice("""
            permissions accessibility=\(AXIsProcessTrusted()) \
            input_monitoring=\(CGPreflightListenEventAccess()) \
            screen_recording=\(CGPreflightScreenCaptureAccess())
            """)
    }

    private func registerFonts() {
        do {
            try Tokens.registerFonts()
        } catch {
            exitWithFault("font registration failed: \(error, privacy: .public)")
        }
    }

    private func startEventTaps(_ settings: SettingsStore, environment: [String: String]) {
        _ =applyMouseScrolling(settings.value(.mouseScrolling))
        panelController?.onScrollToggle = { [unowned self] in toggleScrolling($0, settings: settings) }
        DebugHooks.install(environment: environment)
    }

    private func makeHyperKeyPage(_ settings: SettingsStore) -> HyperKeyPage {
        HyperKeyPage(
            setEnabled: { [unowned self] isOn, includeShift in
                save(includeShift, for: .hyperKeyIncludeShift)
                let turnedOn = hyperKey.apply(enabled: isOn, includeShift: includeShift)
                save(turnedOn, for: .hyperKeyEnabled)
                return turnedOn
            },
            isEnabled: settings.value(.hyperKeyEnabled),
            includeShift: settings.value(.hyperKeyIncludeShift)
        )
    }

    /// The desktop test build never remaps its owner's keys or types snippets into his apps.
    private func startKeyServices(_ snippets: SnippetsRepository, settings: SettingsStore) {
        guard !DesktopTestBuild.isActive else { return }
        // A crash leaves the mapping set, so every launch puts it back in line with the setting.
        hyperKey.apply(enabled: settings.value(.hyperKeyEnabled), includeShift: settings.value(.hyperKeyIncludeShift))
        startKeywordMonitor(snippets, settings: settings)
    }

    private func startKeywordMonitor(_ snippets: SnippetsRepository, settings: SettingsStore) {
        let monitor = KeywordMonitor(thread: eventTaps, snippets: snippets, hotkeys: hotkeyCenter)
        monitor.apply(enabled: settings.value(.snippetExpansionEnabled))
        panelController?.onSnippetsChange = { monitor.keywordsChanged() }
        keywordMonitor = monitor
    }

    /// The switch keeps what the user picked, so expansion starts once the permissions arrive.
    private func makeSnippetsPage(_ settings: SettingsStore) -> SnippetsPage {
        SnippetsPage(
            setEnabled: { [unowned self] isOn in
                save(isOn, for: .snippetExpansionEnabled)
                return keywordMonitor?.apply(enabled: isOn) ?? false
            },
            isEnabled: settings.value(.snippetExpansionEnabled)
        )
    }

    @objc func openAIChat(_ sender: Any?) {
        guard let controller = aiChat() else { return }
        rememberAppBeforeWindow()
        let request = sender as? AIChatRequest
        controller.show(sending: request?.query, chat: request?.chat, keyDown: request?.keyDown)
    }

    /// The one chat controller, shared with Quick AI, so a chat and its streaming reply move to the window intact.
    func aiChat() -> AIChatWindowController? {
        guard let chats, let settings, let keychain else { return nil }
        let controller = aiChatWindow ?? AIChatWindowController(
            repository: chats, settings: settings, keychain: keychain,
            environment: .init(ProcessInfo.processInfo.environment)
        ) { [unowned self] in
            aiChatWindow = nil
            windowClosed()
        }
        aiChatWindow = controller
        return controller
    }

    private func makeAIPage() -> AIPage? {
        guard let settings, let keychain else { return nil }
        return AIPage(
            save: { [unowned self] providers in
                save(providers, for: .aiProviders)
                aiChatWindow?.reloadModels()
            },
            saveKey: { [appLog] key, provider in
                do {
                    try keychain.setKey(key, for: provider)
                } catch {
                    appLog.reportError("""
                        ai.key.save failed provider=\(provider, privacy: .public) \(error, privacy: .public)
                        """)
                    return "Failed to Save Key"
                }
                appLog.notice("ai.key.saved provider=\(provider, privacy: .public) removed=\(key.isEmpty)")
                return nil
            },
            hasKey: { provider in (try? keychain.key(for: provider)) != nil },
            providers: settings.value(.aiProviders)
        )
    }
}
