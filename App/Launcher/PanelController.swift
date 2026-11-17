import AppKit
import HelmCore
import os

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    private let panel = LauncherPanel()
    private let header = SearchHeader()
    private let log = Logger(subsystem: "com.aljan.helm", category: "panel")
    private var state = PanelState.initial
    private var popToRootTimer: Timer?
    private var previousApp: NSRunningApplication?

    override init() {
        super.init()
        let surface = PanelSurface()
        let emptyState = EmptyStateView()
        for view in [header, emptyState] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            surface.addSubview(view)
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: surface.topAnchor),
            header.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            emptyState.topAnchor.constraint(equalTo: header.bottomAnchor),
            emptyState.leadingAnchor.constraint(equalTo: surface.leadingAnchor),
            emptyState.trailingAnchor.constraint(equalTo: surface.trailingAnchor),
            emptyState.bottomAnchor.constraint(equalTo: surface.bottomAnchor)
        ])
        panel.contentView = surface
        surface.layoutSubtreeIfNeeded()
        panel.delegate = self
        panel.onClose = { [unowned self] in send(.close(.default, at: Date())) }
        header.onEscape = { [unowned self] in
            send(.escape(EscapeContext(searchHasText: !header.field.stringValue.isEmpty), at: Date()))
        }
    }

    func hotkeyPressed() {
        send(.hotkey(Date()))
    }

    func windowDidResignKey(_ notification: Notification) {
        send(.resignedKey(toOwnChildWindow: NSApp.keyWindow?.parent === panel, at: Date()))
    }

    private func send(_ event: PanelEvent) {
        let (next, effects) = state.reduce(event)
        state = next
        effects.forEach(run)
    }

    private func run(_ effect: PanelEffect) {
        switch effect {
        case .show: show()
        case .hide: hide()
        case .clearSearch, .popToRoot: header.field.stringValue = ""
        case .scheduleTimer(let date):
            popToRootTimer?.invalidate()
            let timer = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.send(.timerFired) }
            }
            timer.tolerance = 1
            RunLoop.main.add(timer, forMode: .common)
            popToRootTimer = timer
        case .cancelTimer:
            popToRootTimer?.invalidate()
            popToRootTimer = nil
        }
    }

    private func show() {
        if let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != getpid() {
            previousApp = front
        }
        guard let screen = PanelFrame.screen(under: NSEvent.mouseLocation, in: NSScreen.screens.map(\.frame)) else {
            log.error("panel.show failed: no screen")
            return
        }
        panel.setFrame(PanelFrame.frame(for: screen), display: false)
        panel.ignoresMouseEvents = false
        panel.alphaValue = 1
        panel.makeKeyAndOrderFront(nil)
        header.field.selectText(nil)
        log.notice("panel.shown previous=\(self.previousApp?.bundleIdentifier ?? "none", privacy: .public)")
    }

    private func hide() {
        panel.ignoresMouseEvents = true
        panel.alphaValue = 0
        panel.orderOut(nil)
        log.notice("panel.hidden")
    }
}
