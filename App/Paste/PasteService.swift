import AppKit
import Carbon.HIToolbox
import HelmCore
import os

/// Pastes text into another app by writing it to the general pasteboard and posting ⌘V. Posting needs Accessibility,
/// which the caller checks first. The pasteboard gets back what it held before, so a paste never changes it.
@MainActor
enum PasteService {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "paste")
    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    /// How long the target app has to read the pasteboard after ⌘V before the old contents come back.
    private static let restoreDelay: Duration = .milliseconds(300)
    private static let focusTimeout: TimeInterval = 1
    private static let focusPoll: Duration = .milliseconds(10)
    private static var pendingRestore = PasteRestore<[[NSPasteboard.PasteboardType: Data]]>()

    /// Call after the panel hid. Returns, once the pasteboard is restored, false when `app` never became frontmost
    /// with Helm's windows out of key.
    @discardableResult
    static func paste(_ text: String, into app: NSRunningApplication) async -> Bool {
        let pasteboard = NSPasteboard.general
        let saved = pendingRestore.contentsToSave(changeCount: pasteboard.changeCount) { savedItems(of: pasteboard) }
        pasteboard.clearContents()
        // The transient mark tells clipboard history to skip this write.
        pasteboard.declareTypes([.string, transientType], owner: nil)
        pasteboard.setString(text, forType: .string)
        pasteboard.setData(Data(), forType: transientType)
        let ticket = pendingRestore.wrote(saved, changeCount: pasteboard.changeCount)
        if !app.isActive { app.activate() }
        let isKey = await waitUntilKey(app)
        if isKey {
            postCommandV()
            log.notice("paste.posted app=\(app.bundleIdentifier ?? "none", privacy: .public)")
        } else {
            log.error("paste.failed app=\(app.bundleIdentifier ?? "none", privacy: .public) never became key")
        }
        try? await Task.sleep(for: restoreDelay)
        restore(pendingRestore.finish(ticket, changeCount: pasteboard.changeCount), to: pasteboard)
        return isKey
    }

    private static func waitUntilKey(_ app: NSRunningApplication) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + focusTimeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if front == app.processIdentifier, NSApp.keyWindow == nil { return true }
            try? await Task.sleep(for: focusPoll)
        }
        return false
    }

    private static func postCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: isDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }

    private static func savedItems(of pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            Dictionary(item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }) { first, _ in
                first
            }
        }
    }

    /// `saved` is nil when a newer paste owns the restore or another app wrote the pasteboard, so a newer copy is
    /// never lost.
    private static func restore(_ saved: [[NSPasteboard.PasteboardType: Data]]?, to pasteboard: NSPasteboard) {
        guard let saved else {
            log.notice("paste.restore skipped")
            return
        }
        pasteboard.clearContents()
        let items = saved.map { types in
            let item = NSPasteboardItem()
            for (type, data) in types { item.setData(data, forType: type) }
            return item
        }
        if !items.isEmpty { pasteboard.writeObjects(items) }
        log.notice("paste.restored items=\(items.count)")
    }
}
