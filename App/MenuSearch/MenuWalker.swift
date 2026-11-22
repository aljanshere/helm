import AppKit
import ErrorReports
import HelmCore
import os

/// One enabled leaf item of a menu bar, with the element `AXPress` runs on.
struct MenuEntry: @unchecked Sendable {
    // An AXUIElement is an immutable reference to the remote element, so it can cross threads.
    let record: MenuItemRecord
    let element: AXUIElement
}

/// Reads an app's menu bar through Accessibility. Every call here can block for the messaging timeout, so it runs
/// off the main thread.
enum MenuWalker {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "menus")
    private static let attributes = [
        kAXTitleAttribute, kAXEnabledAttribute, kAXChildrenAttribute, kAXMenuItemCmdCharAttribute,
        kAXMenuItemCmdModifiersAttribute, kAXMenuItemCmdGlyphAttribute
    ]

    private struct Hung: Error {}

    private struct Item {
        let title: String
        let isEnabled: Bool
        let submenu: AXUIElement?
        let shortcut: MenuShortcut?
    }

    /// Calls `onMenu` once per top-level menu, in menu bar order, and skips the Apple menu, which is the system's,
    /// not the app's. A hung app ends the walk at its first timeout, so it costs at most one.
    static func walk(pid: pid_t, onMenu: ([MenuEntry]) -> Void) {
        // The system-wide element sets the timeout for every element, as window management does.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1)
        let app = AXUIElementCreateApplication(pid)
        do {
            guard let bar = try value(kAXMenuBarAttribute, of: app).flatMap(asElement) else {
                return log.reportError("menu.walk no menu bar pid=\(pid)")
            }
            var count = 0
            for barItem in try children(of: bar).dropFirst() {
                guard !Task.isCancelled else { return }
                guard let item = try item(barItem), item.isEnabled, let menu = item.submenu else { continue }
                let entries = try leaves(in: menu, path: [item.title])
                count += entries.count
                onMenu(entries)
            }
            log.notice("menu.walk done pid=\(pid) items=\(count)")
        } catch {
            log.reportError("menu.walk hung pid=\(pid)")
        }
    }

    /// Runs off the main thread, because a hung app would hold the caller for the timeout.
    static func press(_ entry: MenuEntry) {
        let path = entry.record.displayPath
        DispatchQueue.global(qos: .userInitiated).async {
            let error = AXUIElementPerformAction(entry.element, kAXPressAction as CFString)
            guard error != .success else { return log.notice("menu.press path=\(path, privacy: .public)") }
            log.reportError("menu.press failed path=\(path, privacy: .public) error=\(error.rawValue)")
        }
    }

    private static func leaves(in menu: AXUIElement, path: [String]) throws -> [MenuEntry] {
        var entries: [MenuEntry] = []
        for element in try children(of: menu) {
            guard !Task.isCancelled else { break }
            // A separator has no title; a disabled submenu holds only disabled items.
            guard let item = try item(element), !item.title.isEmpty, item.isEnabled else { continue }
            let itemPath = path + [item.title]
            if let submenu = item.submenu {
                entries += try leaves(in: submenu, path: itemPath)
            } else {
                let record = MenuItemRecord(path: itemPath, shortcut: item.shortcut, isEnabled: true)
                entries.append(MenuEntry(record: record, element: element))
            }
        }
        return entries
    }

    /// One round trip for every attribute a row needs.
    private static func item(_ element: AXUIElement) throws -> Item? {
        var values: CFArray?
        let error = AXUIElementCopyMultipleAttributeValues(element, attributes as CFArray, [], &values)
        if error == .cannotComplete { throw Hung() }
        guard error == .success, let values = values as? [AnyObject], values.count == 6,
              let title = values[0] as? String else { return nil }
        let modifiers = AXMenuItemModifiers(rawValue: UInt32((values[4] as? Int) ?? 0))
        return Item(
            title: title,
            isEnabled: (values[1] as? Bool) ?? false,
            submenu: (values[2] as? [AnyObject])?.first.flatMap(asElement),
            shortcut: MenuShortcut(char: values[3] as? String, modifiers: modifiers, glyph: values[5] as? Int)
        )
    }

    private static func children(of element: AXUIElement) throws -> [AXUIElement] {
        ((try value(kAXChildrenAttribute, of: element)) as? [AnyObject] ?? []).compactMap(asElement)
    }

    private static func value(_ attribute: String, of element: AXUIElement) throws -> CFTypeRef? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        if error == .cannotComplete { throw Hung() }
        return error == .success ? value : nil
    }

    private static func asElement(_ value: AnyObject) -> AXUIElement? {
        CFGetTypeID(value) == AXUIElementGetTypeID() ? unsafeDowncast(value, to: AXUIElement.self) : nil
    }
}
