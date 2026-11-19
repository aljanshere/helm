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
                policy.update { $0.close("onboarding") }
                appLog.notice("onboarding.closed skipped=\(skipped.map(String.init) ?? "quit", privacy: .public)")
            }
        )
        onboardingWindow = controller
        present(controller, as: "onboarding")
    }

    /// Shows a regular Helm window, Settings or onboarding, in front with the launcher hidden.
    func present(_ controller: NSWindowController, as name: String) {
        policy.update { $0.open(name) }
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
}

extension PanelController {
    func showOnboarding() {
        NSApp.sendAction(#selector(AppDelegate.showOnboarding(_:)), to: nil, from: nil)
    }
}
