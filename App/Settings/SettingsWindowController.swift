import AppKit
import SwiftUI

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let onClose: () -> Void

    init(
        general: GeneralPage, commands: CommandsPage, hyperKey: HyperKeyPage, snippets: SnippetsPage,
        aiPage: AIPage, clipboard: ClipboardPage, onClose: @escaping () -> Void
    ) {
        self.onClose = onClose
        let window = NSWindow(
            contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false
        )
        window.title = "Helm Settings"
        // Tabs side by side overflow the 600-point pages once there are six; stacked labels fit.
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        let content = NSHostingController(rootView: TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            commands.tabItem { Label("Commands", systemImage: "command") }
            hyperKey.tabItem { Label("Hyper Key", systemImage: "capslock") }
            snippets.tabItem { Label("Snippets", systemImage: "text.quote") }
            aiPage.tabItem { Label("AI", systemImage: "sparkles") }
            clipboard.tabItem { Label("Clipboard", systemImage: "doc.on.clipboard") }
            PermissionsPage().tabItem { Label("Permissions", systemImage: "lock.shield") }
        })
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
