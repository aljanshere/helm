import AppKit
import HelmCore

extension AppDelegate {
    /// Saves what turned on: without Accessibility, mouse scrolling stays off, as the Hyper key does.
    func applyMouseScrolling(_ next: ScrollSettings) -> ScrollSettings {
        var applied = next
        applied.isEnabled = mouseScroll.apply(next)
        save(applied, for: .mouseScrolling)
        return applied
    }

    func toggleScrolling(_ toggle: ScrollToggle, settings: SettingsStore) -> String {
        let next = toggle.toggled(settings.value(.mouseScrolling))
        let applied = applyMouseScrolling(next)
        return applied.isEnabled == next.isEnabled ? toggle.message(applied) : "Helm Needs Accessibility Access"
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
