import AppKit
import HelmCore

enum AboutMenu {
    static func settingsItem() -> NSMenuItem {
        item("Settings…", #selector(AppDelegate.openSettings(_:)), ShortcutTable.keys(for: .openSettings))
    }

    static func quitItem() -> NSMenuItem {
        NSMenuItem(title: "Quit Helm", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    /// ⇧⌘K opens the menu, and a hidden item with the same keys closes it, because a tracking menu eats the keys.
    static func make() -> NSMenu {
        let menu = NSMenu()
        let toggle = item("Close", #selector(NSMenu.cancelTracking), ShortcutTable.keys(for: .toggleAboutMenu))
        toggle.target = menu
        toggle.isHidden = true
        toggle.allowsKeyEquivalentWhenHidden = true
        menu.items = [settingsItem(), quitItem(), toggle]
        return menu
    }

    private static func item(_ title: String, _ action: Selector, _ keys: KeyCombo) -> NSMenuItem {
        let key = keys.description.split(separator: "+").last.map(String.init) ?? ""
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        let pairs: [(Modifiers, NSEvent.ModifierFlags)] = [(.ctrl, .control), (.opt, .option), (.shift, .shift),
                                                           (.cmd, .command)]
        item.keyEquivalentModifierMask = pairs.filter { keys.modifiers.contains($0.0) }
            .reduce(into: []) { $0.insert($1.1) }
        return item
    }
}
