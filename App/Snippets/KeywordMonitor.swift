import AppKit
import Carbon.HIToolbox
import ErrorReports
import HelmCore
import os
import Synchronization

/// What the keyword tap's thread and the main thread share.
private final class Shared: Sendable {
    struct State {
        var buffer = KeywordBuffer(keywords: [])
        /// The current keyboard layout's dead keys, nil for a layout without Unicode key data.
        var deadKeys: DeadKeys?
        /// Kept here as well, so a new layout's dead keys get them.
        var hotkeys: Set<KeyCombo> = []
        /// Helm's own fields never expand, so the snippet form can hold a keyword.
        var helmHasKey = false

        mutating func handle(_ event: KeywordEvent) -> KeywordMatch? {
            if case .typed = event {} else { deadKeys?.reset() }
            return buffer.handle(event)
        }
    }

    let state = Mutex(State())

    func handle(_ event: KeywordEvent) -> KeywordMatch? {
        state.withLock { $0.handle(event) }
    }

    /// Text Input Sources wants the main thread, where the input-source notification arrives.
    func layoutChanged() {
        var deadKeys = TISCopyCurrentKeyboardLayoutInputSource().flatMap { DeadKeys($0.takeRetainedValue()) }
        state.withLock { state in
            deadKeys?.hotkeys = state.hotkeys
            state.deadKeys = deadKeys
        }
    }

    func hotkeysChanged(_ hotkeys: Set<KeyCombo>) {
        state.withLock { state in
            state.hotkeys = hotkeys
            state.deadKeys?.hotkeys = hotkeys
        }
    }
}

/// Replaces a snippet keyword typed in any app with the snippet. A listen-only tap on the shared event-tap thread
/// feeds the typed-keyword buffer; the expansion runs on the main thread through `PasteService`. Typed text is never
/// logged.
@MainActor
final class KeywordMonitor {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "snippets")
    private nonisolated static let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private let thread: EventTapThread
    private let snippets: SnippetsRepository
    private let shared = Shared()
    private var tap: EventTapThread.Tap?

    init(thread: EventTapThread, snippets: SnippetsRepository, hotkeys: HotkeyCenter?) {
        self.thread = thread
        self.snippets = snippets
        keywordsChanged()
        shared.layoutChanged()
        // The tap reads the combos under its own lock, so a hotkey's key-down needs no hop to the main thread.
        if let hotkeys {
            hotkeys.onChange = { [shared, unowned hotkeys] in shared.hotkeysChanged(hotkeys.registered) }
            shared.hotkeysChanged(hotkeys.registered)
        }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didActivateApplicationNotification) { shared in
            _ = shared.handle(.appSwitch)
        }
        let inputSourceChanged = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
        observe(DistributedNotificationCenter.default(), inputSourceChanged) { shared in shared.layoutChanged() }
        observe(.default, NSWindow.didBecomeKeyNotification) { shared in
            shared.state.withLock { $0.helmHasKey = true }
        }
        observe(.default, NSWindow.didResignKeyNotification) { shared in
            shared.state.withLock { $0.helmHasKey = false }
        }
    }

    /// The fill-ins Search Snippets and expansion share. `{clipboard}` reads the user's copy, not a paste in flight.
    static func expand(_ snippet: Snippet) -> SnippetExpansion {
        SnippetExpander { PasteService.clipboardText() }.expand(snippet.text)
    }

    /// Returns whether expansion runs. macOS refuses the tap without Input Monitoring.
    @discardableResult
    func apply(enabled: Bool) -> Bool {
        if let tap { thread.remove(tap) }
        tap = enabled ? thread.add(
            [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown], options: .listenOnly,
            handler: Self.handler(shared) { [weak self] match, seenAt in self?.expand(match, seenAt: seenAt) }
        ) : nil
        Self.log.notice("snippet.expansion on=\(self.tap != nil) wanted=\(enabled)")
        return tap != nil
    }

    func keywordsChanged() {
        let buffer = KeywordBuffer(keywords: snippets.all.compactMap(\.keyword))
        shared.state.withLock { $0.buffer = buffer }
    }

    private func observe(
        _ center: NotificationCenter, _ name: Notification.Name, _ handle: @escaping @Sendable (Shared) -> Void
    ) {
        let shared = shared
        _ = center.addObserver(forName: name, object: nil, queue: nil) { _ in handle(shared) }
    }

    private nonisolated static func handler(
        _ shared: Shared, onMatch: @escaping @MainActor (KeywordMatch, UInt64) -> Void
    ) -> EventTapThread.Handler {
        { type, event in
            let start = DispatchTime.now().uptimeNanoseconds
            let match = shared.state.withLock { state -> KeywordMatch? in
                // Secure input (a password field) and Helm's own windows never reach the buffer, so nothing typed
                // there can complete a keyword later.
                guard !state.helmHasKey, !IsSecureEventInputEnabled() else {
                    _ = state.handle(.caretJump)
                    return nil
                }
                return keywordEvent(type, event, &state.deadKeys).flatMap { state.handle($0) }
            }
            if let match {
                DispatchQueue.main.async { MainActor.assumeIsolated { onMatch(match, start) } }
            }
            perfLog.notice("keyword_tap_us=\((DispatchTime.now().uptimeNanoseconds - start) / 1000)")
            return event
        }
    }

    private nonisolated static func keywordEvent(
        _ type: CGEventType, _ event: CGEvent, _ deadKeys: inout DeadKeys?
    ) -> KeywordEvent? {
        switch type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            return .click
        case .keyDown:
            var length = 0
            var characters = [UniChar](repeating: 0, count: 8)
            event.keyboardGetUnicodeString(
                maxStringLength: characters.count, actualStringLength: &length, unicodeString: &characters
            )
            let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
            let modifiers = modifiers(event.flags)
            let text = String(utf16CodeUnits: characters, count: length)
            guard deadKeys != nil else {
                return KeywordEvent(keyCode: keyCode, modifiers: modifiers, characters: text)
            }
            let capsLock = event.flags.contains(.maskAlphaShift)
            return deadKeys?.event(keyCode: keyCode, modifiers: modifiers, capsLock: capsLock, characters: text)
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // Keys went by unseen, so the buffer no longer matches the text.
            return .caretJump
        default:
            return nil
        }
    }

    private nonisolated static func modifiers(_ flags: CGEventFlags) -> Modifiers {
        [(CGEventFlags.maskControl, Modifiers.ctrl), (.maskAlternate, .opt), (.maskShift, .shift), (.maskCommand, .cmd)]
            .filter { flags.contains($0.0) }
            .reduce(into: Modifiers()) { $0.formUnion($1.1) }
    }

    /// One Backspace per keyword character, then the paste, then ← presses up to `{cursor}`.
    private func expand(_ match: KeywordMatch, seenAt start: UInt64) {
        guard let snippet = snippets.all.first(where: { $0.keyword == match.keyword }) else { return }
        guard PermissionCenter.isGranted(.accessibility), let target = PasteService.currentTarget() else {
            Self.log.reportError("snippet.expand skipped id=\(snippet.id, privacy: .public) no accessibility or target")
            return
        }
        let expansion = Self.expand(snippet)
        PasteService.post(kVK_Delete, times: match.deleteCount)
        Task {
            await PasteService.paste(expansion.text, into: target) {
                PasteService.post(kVK_LeftArrow, times: expansion.caretOffsetFromEnd)
                let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
                Self.perfLog.notice("snippet_expand_ms=\(elapsed, format: .fixed(precision: 2))")
            }
        }
        Self.log.notice("snippet.expanded id=\(snippet.id, privacy: .public)")
    }
}
