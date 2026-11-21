import AppKit
import HelmCore

enum AboutMenu {
    static func settingsItem() -> NSMenuItem {
        item("Settings…", #selector(AppDelegate.openSettings(_:)), ShortcutTable.keys(for: .openSettings))
    }

    static func quitItem() -> NSMenuItem {
        NSMenuItem(title: "Quit Helm", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    }

    /// The left pill's menu, shown in the ⌘K panel under a header with Helm's name and version.
    static func sections() -> [ActionSection] {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return [
            ActionSection(title: "Helm v\(version)", actions: [AboutAction.settings.action]),
            ActionSection(title: nil, actions: [AboutAction.quit.action])
        ]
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

/// A row of the About menu. The ids carry a prefix, because `ItemAction` already has a `quit` for apps.
enum AboutAction: String {
    case settings = "about.settings"
    case quit = "about.quit"

    var action: Action {
        switch self {
        case .settings:
            Action(id: rawValue, title: "Settings", shortcut: ShortcutTable.keys(for: .openSettings),
                   icon: .symbol("gearshape"))
        case .quit: Action(id: rawValue, title: "Quit Helm", icon: .symbol("power"))
        }
    }
}
