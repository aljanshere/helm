import AppKit

@MainActor
final class StatusItemController {
    private var item: NSStatusItem?

    var isShown: Bool {
        get { item != nil }
        set {
            guard newValue != isShown else { return }
            guard newValue else {
                item.map(NSStatusBar.system.removeStatusItem)
                item = nil
                return
            }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = NSImage(systemSymbolName: "helm", accessibilityDescription: "Helm")
            item.button?.setAccessibilityIdentifier("helm.statusItem")
            let menu = NSMenu()
            menu.items = [
                NSMenuItem(title: "Open Helm", action: #selector(AppDelegate.openLauncher(_:)), keyEquivalent: ""),
                NSMenuItem(title: "Toggle Notes", action: #selector(AppDelegate.toggleNotes(_:)), keyEquivalent: ""),
                .separator(),
                AboutMenu.settingsItem(),
                AboutMenu.quitItem()
            ]
            item.menu = menu
            self.item = item
        }
    }
}
