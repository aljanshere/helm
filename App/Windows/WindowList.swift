import AppKit
import ErrorReports
import HelmCore
import os

/// The window number behind an Accessibility window. Private, but the only link between Accessibility and the
/// window server's front-to-back order.
@_silgen_name("_AXUIElementGetWindow")
private func axWindowNumber(_ element: AXUIElement, _ number: UnsafeMutablePointer<CGWindowID>) -> AXError

/// An open window and the Accessibility element that acts on it. Accessibility calls are safe from any thread, so the
/// element may cross to the task that reads or raises it.
struct ListedWindow: @unchecked Sendable {
    let record: WindowRecord
    let element: AXUIElement
    let appURL: URL?
}

enum WindowList {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "windows")
    private static let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")

    /// What the apps answered by then shows, and each later answer updates it, so a hung app never holds the list.
    private static let firstListDeadline = Duration.milliseconds(100)

    /// Every app answers on its own task, so a hung app costs one messaging timeout and never blocks the main thread.
    /// `publish` gets the whole list once all apps answered, or earlier at the deadline and again per late answer.
    @MainActor static func load(publish: ([ListedWindow]) -> Void) async {
        let start = ProcessInfo.processInfo.systemUptime
        let own = getpid()
        let order = frontToBack()
        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != own }
            .map { (pid: $0.processIdentifier, name: $0.localizedName ?? "", url: $0.bundleURL, isHidden: $0.isHidden) }
        var found: [ListedWindow] = []
        func ordered() -> [ListedWindow] {
            let byNumber = Dictionary(found.map { ($0.record.windowNumber, $0) }) { first, _ in first }
            return WindowOrdering.ordered(found.map(\.record), frontToBack: order, excluding: own)
                .compactMap { byNumber[$0.windowNumber] }
        }
        await withTaskGroup(of: [ListedWindow]?.self) { group in
            for app in apps {
                group.addTask { windows(of: app.pid, appName: app.name, appURL: app.url, isHidden: app.isHidden) }
            }
            group.addTask {
                try? await Task.sleep(for: firstListDeadline)
                return nil
            }
            var waiting = apps.count
            var isLate = false
            for await answer in group {
                guard waiting > 0 else { break }
                guard let answer else {
                    isLate = true
                    publish(ordered())
                    continue
                }
                found += answer
                waiting -= 1
                if waiting == 0 { break }
                if isLate { publish(ordered()) }
            }
            group.cancelAll()
        }
        let list = ordered()
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        perfLog.notice("window_list_ms=\(elapsed, format: .fixed(precision: 2)) windows=\(list.count)")
        publish(list)
    }

    /// Minimizes every window of another app whose middle is on `display`, a Cocoa screen frame. The minimizing runs
    /// off the main thread.
    @MainActor static func minimizeWindows(on display: CGRect) async {
        var listed: [ListedWindow] = []
        await load { listed = $0 }
        let flip = NSScreen.screens.first?.frame.height ?? 0
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        let middles = (info as? [[String: Any]] ?? []).reduce(into: [CGWindowID: CGPoint]()) { middles, window in
            guard let number = (window[kCGWindowNumber as String] as? NSNumber)?.uint32Value,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return }
            middles[number] = CGPoint(x: frame.midX, y: flip - frame.midY)
        }
        let shown = listed.filter { window in
            !window.record.isMinimized && middles[window.record.windowNumber].map(display.contains) == true
        }
        log.notice("window.minimize_on_display windows=\(shown.count)")
        for window in shown { Task.detached { WindowControl.minimize(window) } }
    }

    private static func frontToBack() -> [CGWindowID] {
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return (info as? [[String: Any]] ?? []).compactMap { window in
            guard (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0 else { return nil }
            return (window[kCGWindowNumber as String] as? NSNumber)?.uint32Value
        }
    }

    /// No subrole filter: a minimized TextEdit window reports `AXDialog`. Floating panels stay out because they are
    /// not on layer 0. One round trip per window reads its title and minimized state.
    private static func windows(of pid: pid_t, appName: String, appURL: URL?, isHidden: Bool) -> [ListedWindow] {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(app(pid), kAXWindowsAttribute as CFString, &value)
        guard error == .success, let elements = value as? [AXUIElement] else {
            if error == .cannotComplete { log.reportError("window.list app did not answer pid=\(pid)") }
            return []
        }
        let attributes = [kAXTitleAttribute, kAXMinimizedAttribute] as CFArray
        return elements.compactMap { element in
            AXUIElementSetMessagingTimeout(element, messagingTimeout)
            var number: CGWindowID = 0
            var values: CFArray?
            guard axWindowNumber(element, &number) == .success,
                  AXUIElementCopyMultipleAttributeValues(element, attributes, [], &values) == .success,
                  let values = values as? [Any], values.count == 2 else { return nil }
            let title = values[0] as? String ?? ""
            let record = WindowRecord(
                pid: pid, windowNumber: number, title: title.isEmpty ? appName : title, appName: appName,
                isMinimized: values[1] as? Bool ?? false, isAppHidden: isHidden
            )
            return ListedWindow(record: record, element: element, appURL: appURL)
        }
    }

    /// Accessibility waits 6 s for an app by default. The timeout is set per element, so other Accessibility calls
    /// in Helm keep theirs.
    static let messagingTimeout: Float = 1

    static func app(_ pid: pid_t) -> AXUIElement {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, messagingTimeout)
        return app
    }
}

/// A step that fails moves on to the next, but a step the app did not answer stops the rest, so a hung app costs one
/// messaging timeout. Runs off the main thread.
enum WindowControl {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "windows")

    /// Shows its hidden app, unminimizes the window, brings its app to the front, raises it, and makes it main.
    static func raise(_ window: ListedWindow) {
        let app = WindowList.app(window.record.pid)
        var steps: [() -> AXError] = []
        if window.record.isAppHidden {
            steps.append { AXUIElementSetAttributeValue(app, kAXHiddenAttribute as CFString, kCFBooleanFalse) }
        }
        if window.record.isMinimized {
            steps.append {
                AXUIElementSetAttributeValue(window.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
        }
        steps += [
            { AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue) },
            { AXUIElementPerformAction(window.element, kAXRaiseAction as CFString) },
            { AXUIElementSetAttributeValue(window.element, kAXMainAttribute as CFString, kCFBooleanTrue) }
        ]
        run(steps, name: "raise", on: window)
    }

    static func minimize(_ window: ListedWindow) {
        run([{ AXUIElementSetAttributeValue(window.element, kAXMinimizedAttribute as CFString, kCFBooleanTrue) }],
            name: "minimize", on: window)
    }

    static func close(_ window: ListedWindow) {
        var button: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(window.element, kAXCloseButtonAttribute as CFString, &button)
        guard error == .success, let button, CFGetTypeID(button) == AXUIElementGetTypeID() else {
            log.reportError("window.close no close button error=\(error.rawValue)")
            return
        }
        let close = unsafeDowncast(button, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(close, WindowList.messagingTimeout)
        run([{ AXUIElementPerformAction(close, kAXPressAction as CFString) }], name: "close", on: window)
    }

    private static func run(_ steps: [() -> AXError], name: String, on window: ListedWindow) {
        let number = window.record.windowNumber
        var failed = false
        for step in steps {
            let error = step()
            guard error != .success else { continue }
            log.reportError("window.\(name, privacy: .public) failed error=\(error.rawValue) window=\(number)")
            if error == .cannotComplete { return }
            failed = true
        }
        guard !failed else { return }
        log.notice("window.\(name, privacy: .public) window=\(number)")
    }
}
