import AppKit
import HelmCore

extension AppDelegate {
    func startEventTaps(_ settings: SettingsStore, environment: [String: String]) {
        _ = applyMouseScrolling(settings.value(.mouseScrolling))
        panelController?.onScrollToggle = { [unowned self] in toggleScrolling($0, settings: settings) }
        DebugHooks.install(environment: environment)
    }

    /// Saves what turned on, so the stored setting, and the page that reads it, always match the tap: without
    /// Accessibility, mouse scrolling stays off, at launch too.
    func applyMouseScrolling(_ next: ScrollSettings) -> ScrollSettings {
        var applied = next
        applied.isEnabled = mouseScroll.apply(next)
        save(applied, for: .mouseScrolling)
        return applied
    }

    /// A toggle macOS refuses changes nothing, so its flag is not saved either.
    func toggleScrolling(_ toggle: ScrollToggle, settings: SettingsStore) -> String {
        let next = toggle.toggled(settings.value(.mouseScrolling))
        guard mouseScroll.apply(next) || !next.isEnabled else { return "Helm Needs Accessibility Access" }
        save(next, for: .mouseScrolling)
        return toggle.message(next)
    }

    func makeMouseScrollingPage(_ settings: SettingsStore) -> MouseScrollingPage {
        MouseScrollingPage(
            apply: { [unowned self] next in applyMouseScrolling(next) }, settings: settings.value(.mouseScrolling)
        )
    }
}

extension PanelController {
    func runScrollToggle(_ toggle: ScrollToggle) {
        let screen = panel.screen?.frame ?? NSScreen.main?.frame
        send(.commandRan(closesWindow: true, at: Date()))
        let message = onScrollToggle(toggle)
        log.notice("scroll_toggle.ran id=\(toggle.rawValue, privacy: .public) hud=\(message, privacy: .public)")
        if let screen { hud.show(message, on: screen) }
    }
}
