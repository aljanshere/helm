import AppKit

/// Helm never shows a menu bar, but ⌘X, ⌘C, ⌘V, ⌘A, and ⌘Z in the search field reach the field editor only through
/// the main menu's key equivalents.
enum MainMenu {
    static func make() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.items = [
            NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"),
            NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z"),
            .separator(),
            NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"),
            NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"),
            NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        ]
        let menu = NSMenu()
        // AppKit treats the first item as the app menu, whatever it holds.
        for submenu in [NSMenu(title: "Helm"), edit] {
            let item = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: "")
            item.submenu = submenu
            menu.addItem(item)
        }
        return menu
    }
}
