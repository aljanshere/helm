import AppKit
import Carbon.HIToolbox
import ErrorReports
import HelmCore
import os

/// Pastes text into another app or one of Helm's windows by writing it to the general pasteboard and posting ⌘V.
/// Posting needs Accessibility, which the caller checks first. The pasteboard gets back what it held before, so a
/// paste never changes it.
@MainActor
enum PasteService {
    typealias Target = PasteTarget<NSWindow, NSRunningApplication>
    private static let log = Logger(subsystem: "com.aljan.helm", category: "paste")
    private static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    /// How long the target app has to read the pasteboard after ⌘V before the old contents come back.
    private static let restoreDelay: Duration = .milliseconds(300)
    private static let focusTimeout: TimeInterval = 1
    private static let focusPoll: Duration = .milliseconds(10)
    private static var pendingRestore = PasteRestore<[[NSPasteboard.PasteboardType: Data]]>()
    /// The pasteboard's `changeCount` right after the last restore, which clipboard history skips because it puts
    /// back an older copy rather than making a new one.
    private(set) static var restoredChangeCount: Int?

    /// Where keys go right now: Helm's own key window, or the frontmost app when it is not Helm.
    static func currentTarget() -> Target? {
        let front = NSWorkspace.shared.frontmostApplication
        return Target(keyWindow: NSApp.keyWindow, otherApp: front?.processIdentifier == getpid() ? nil : front)
    }

    static func name(of target: Target?) -> String {
        switch target {
        case .window(let window): "window:\(window.title)"
        case .app(let app): app.bundleIdentifier ?? "none"
        case nil: "none"
        }
    }

    /// What the paste actions name: the app, or a Helm window such as Notes with Helm's icon. An AI Chat window is
    /// titled with its chat, so it is named by its kind.
    static func destination(of target: Target?) -> PasteDestination? {
        switch target {
        case .window(let window):
            let name = window.windowController is AIChatWindowController ? "AI Chat"
                : window.title.isEmpty ? "Helm" : window.title
            return PasteDestination(name: name, icon: .file(Bundle.main.bundleURL))
        case .app(let app):
            return app.localizedName.flatMap { name in
                app.bundleURL.map { PasteDestination(name: name, icon: .file($0)) }
            }
        case nil: return nil
        }
    }

    /// The text the user last put on the pasteboard, even while a paste's own write still sits there, so a snippet
    /// expanded right after another fills `{clipboard}` with the user's copy.
    static func clipboardText() -> String? {
        let pasteboard = NSPasteboard.general
        guard let saved = pendingRestore.pendingContents(changeCount: pasteboard.changeCount) else {
            return pasteboard.string(forType: .string)
        }
        return saved.lazy.compactMap { $0[.string].flatMap { String(data: $0, encoding: .utf8) } }.first
    }

    /// Call after the panel hid and handed focus back. `afterPosting` runs right after ⌘V is posted, so keys it
    /// posts reach the target after the paste. Returns, once the pasteboard is restored, false when `target` never
    /// got the keyboard.
    @discardableResult
    static func paste(_ text: String, into target: Target, afterPosting: () -> Void = {}) async -> Bool {
        await paste([[.string: Data(text.utf8)]], into: target, afterPosting: afterPosting)
    }

    /// Pastes pasteboard items, one dictionary of types per item, such as a clipboard history entry with its rich
    /// text or several files.
    @discardableResult
    static func paste(
        _ items: [[NSPasteboard.PasteboardType: Data]], into target: Target, afterPosting: () -> Void = {}
    ) async -> Bool {
        let pasteboard = NSPasteboard.general
        let saved = pendingRestore.contentsToSave(changeCount: pasteboard.changeCount) { savedItems(of: pasteboard) }
        pasteboard.clearContents()
        // The transient mark tells clipboard history to skip this write.
        pasteboard.writeObjects(items.map { types in
            let item = NSPasteboardItem()
            for (type, data) in types { item.setData(data, forType: type) }
            item.setData(Data(), forType: transientType)
            return item
        })
        let ticket = pendingRestore.wrote(saved, changeCount: pasteboard.changeCount)
        let isKey = await waitUntilKeys(reach: target)
        if isKey {
            postCommandV()
            afterPosting()
            log.notice("paste.posted target=\(name(of: target), privacy: .public)")
        } else {
            log.reportError("paste.failed target=\(name(of: target), privacy: .public) never became key")
        }
        try? await Task.sleep(for: restoreDelay)
        restore(pendingRestore.finish(ticket, changeCount: pasteboard.changeCount), to: pasteboard)
        return isKey
    }

    /// Gives `target` the keyboard. The launcher calls it on hide.
    static func focus(_ target: Target) {
        switch target {
        case .window(let window):
            if window.isVisible { window.makeKey() }
        case .app(let app):
            // Hiding the launcher hands key to a floating Helm window such as notes, which keeps it from the app.
            if NSApp.keyWindow != nil { NSApp.deactivate() }
            if !app.isActive { app.activate() }
        }
    }

    private static func waitUntilKeys(reach target: Target) async -> Bool {
        let deadline = ProcessInfo.processInfo.systemUptime + focusTimeout
        while ProcessInfo.processInfo.systemUptime < deadline {
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if target.hasKeys(keyWindow: NSApp.keyWindow, isFrontmost: { $0.processIdentifier == front }) {
                return true
            }
            try? await Task.sleep(for: focusPoll)
        }
        return false
    }

    private static func postCommandV() {
        post(kVK_ANSI_V, flags: .maskCommand)
    }

    /// Posts a key press and release. Explicit `flags` keep a modifier the user still holds off the posted key.
    static func post(_ key: Int, flags: CGEventFlags = [], times: Int = 1) {
        let source = CGEventSource(stateID: .combinedSessionState)
        for _ in 0..<times {
            for isDown in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: isDown)
                event?.flags = flags
                event?.post(tap: .cghidEventTap)
            }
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
        restoredChangeCount = pasteboard.changeCount
        log.notice("paste.restored items=\(items.count)")
    }
}
