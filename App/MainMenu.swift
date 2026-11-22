import AppKit
import HelmCore

/// Helm shows a menu bar only while AI Chat is open, but ⌘X, ⌘C, ⌘V, ⌘A, and ⌘Z in the search field reach the field
/// editor only through the main menu's key equivalents.
enum MainMenu {
    /// The Edit menu's keys, which a search field keeps for its own text.
    static let editKeys = Set(["cmd+z", "shift+cmd+z", "cmd+x", "cmd+c", "cmd+v", "cmd+a"].compactMap(KeyCombo.init))

    static func make() -> NSMenu {
        let helm = NSMenu(title: "Helm")
        helm.items = [AboutMenu.settingsItem(), .separator(), AboutMenu.quitItem()]
        let file = NSMenu(title: "File")
        file.items = [
            NSMenuItem(title: "New Chat", action: #selector(AIChatWindowController.newChat(_:)), keyEquivalent: "n"),
            NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"),
            closeOnQuitKeys()
        ]
        let edit = NSMenu(title: "Edit")
        // The desktop test build runs beside its owner's clipboard, so it has no Cut, Copy or Paste.
        let clipboardItems = DesktopTestBuild.isActive ? [] : [
            NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"),
            NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        ]
        edit.items = [
            NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"),
            NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z"),
            .separator()
        ] + clipboardItems + [
            NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        ]
        let menu = NSMenu()
        // AppKit treats the first item as the app menu, whatever it holds.
        for submenu in [helm, file, edit] {
            let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
            item.submenu = submenu
            menu.addItem(item)
        }
        return menu
    }

    /// ⌘Q closes the window in front instead of quitting, so a habit press never takes the hotkeys away.
    private static func closeOnQuitKeys() -> NSMenuItem {
        let item = NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "q")
        item.isHidden = true
        item.allowsKeyEquivalentWhenHidden = true
        return item
    }
}
