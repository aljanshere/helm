import AppKit
import SwiftUI

/// The tab Settings shows, so AI Chat's Open AI Settings can land on the AI tab.
@Observable
final class SettingsTab {
    enum Page: Hashable {
        case general, commands, hyperKey, snippets, aiTab, clipboard, permissions
    }

    var selected = Page.general
}

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    let tab = SettingsTab()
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
        window.isReleasedWhenClosed = false
        let content = NSHostingController(rootView: SettingsTabs(
            tab: tab, general: general, commands: commands, hyperKey: hyperKey, snippets: snippets, aiPage: aiPage,
            clipboard: clipboard
        ))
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

private struct SettingsTabs: View {
    @Bindable var tab: SettingsTab
    let general: GeneralPage
    let commands: CommandsPage
    let hyperKey: HyperKeyPage
    let snippets: SnippetsPage
    let aiPage: AIPage
    let clipboard: ClipboardPage

    var body: some View {
        TabView(selection: $tab.selected) {
            general.tabItem { Label("General", systemImage: "gearshape") }.tag(SettingsTab.Page.general)
            commands.tabItem { Label("Commands", systemImage: "command") }.tag(SettingsTab.Page.commands)
            hyperKey.tabItem { Label("Hyper Key", systemImage: "capslock") }.tag(SettingsTab.Page.hyperKey)
            snippets.tabItem { Label("Snippets", systemImage: "text.quote") }.tag(SettingsTab.Page.snippets)
            aiPage.tabItem { Label("AI", systemImage: "sparkles") }.tag(SettingsTab.Page.aiTab)
            clipboard.tabItem { Label("Clipboard", systemImage: "doc.on.clipboard") }.tag(SettingsTab.Page.clipboard)
            PermissionsPage().tabItem { Label("Permissions", systemImage: "lock.shield") }
                .tag(SettingsTab.Page.permissions)
        }
    }
}
