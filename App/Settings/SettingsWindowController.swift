import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let onClose: () -> Void

    init(general: GeneralPage, commands: CommandsPage, onClose: @escaping () -> Void) {
        self.onClose = onClose
        let window = NSWindow(
            contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.title = "Helm Settings"
        window.isReleasedWhenClosed = false
        let content = NSHostingController(rootView: TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            commands.tabItem { Label("Commands", systemImage: "command") }
        })
        // The window follows the selected page's size, as the Commands table is wider than General.
        content.sizingOptions = .preferredContentSize
        window.contentViewController = content
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        onClose()
    }
}
