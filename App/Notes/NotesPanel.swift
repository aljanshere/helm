import AppKit
import HelmCore
import os
import NotesCore
import NotesUI
import SwiftUI

final class NotesPanel: NSPanel, NSWindowDelegate {
    private let log = Logger(subsystem: "com.aljan.helm", category: "notes")
    private let store: NoteStore
    private let settings: NotesCore.Settings
    private lazy var keymap: KeymapContext = {
        var context = KeymapContext(store: store, window: self)
        context.onEscape = { [weak self] in self?.hide() }
        context.escapeBehavior = { [weak self] in self?.settings.escapeBehavior ?? .closesWindow }
        context.onResignFocus = { [weak self] in self?.resignFocus() }
        context.onAction = { [weak self] id in self?.run(id) }
        context.onOpenPanel = { [weak self] view in
            guard let self else { return }
            let panel = actionPanel ?? NotesActionPanelWindow(store: store, settings: settings) { [weak self] id in
                guard let self else { return }
                Keymap.runAction(id, keymap)
            }
            actionPanel = panel
            panel.show(view, over: self, context: keymap.actionContext)
        }
        return context
    }()
    /// Created on first open.
    private var actionPanel: NotesActionPanelWindow?
    private lazy var autoSizer = WindowAutoSizer(window: self, settings: settings)
    var onCreateQuicklink: (_ name: String, _ link: String) -> Void = { _, _ in }

    init(store: NoteStore, settings: NotesCore.Settings) {
        self.store = store
        self.settings = settings
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.initialSize(saved: settings.windowSize)),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        minSize = Self.minimumSize
        // The hidden title names the window in the window list, where helmctl finds it.
        title = "Notes"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        // An empty unified toolbar makes the title bar 52 pt tall, so the traffic lights sit on the title's line.
        toolbar = NSToolbar()
        toolbarStyle = .unified
        // The window sizes itself to its text, so zoom stays grey like minimize.
        standardWindowButton(.zoomButton)?.isEnabled = false
        isMovableByWindowBackground = true
        isFloatingPanel = true
        level = .floating
        // Every Space, over full-screen apps, and in every app's Stage Manager set: it stays while the user works.
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        delegate = self

        let host = NSHostingView(rootView: NotesView(store: store, settings: settings) { [weak self] id in
            guard let self else { return }
            Keymap.runAction(id, keymap)
        } onOpenPanel: { [weak self] view in
            self?.keymap.onOpenPanel(view)
        } onContentChange: { [weak self] in
            self?.autoSizer.scheduleFit()
        })
        host.sizingOptions = []
        contentView = PanelSurface(cornerRadius: Theme.windowRadius, content: host)

        // The saved position is the window's top-left corner.
        if let origin = settings.windowOrigin {
            setFrameTopLeftPoint(origin)
        } else {
            center()
        }

        // Any window's key change can move the keyboard into or out of the notes window or a window over it.
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateFocus() }
            }
        }
        updateFocus()
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveFrame() }
        }
    }

    /// The actions panel's width plus margins, and the auto-size floor. A drag by hand stops at 162 pt tall (measured).
    static let minimumSize = NSSize(width: ActionPanelView.width + 16, height: 128)

    /// The size the window had when last saved, or a portrait page at first use, never under the minimum.
    private static func initialSize(saved: NSSize?) -> NSSize {
        let size = saved ?? NSSize(width: 460, height: 580)
        return NSSize(width: max(size.width, minimumSize.width), height: max(size.height, minimumSize.height))
    }

    override var canBecomeKey: Bool { true }

    /// The notes window, or its ⌘K panel, popover or sheet, has the keyboard.
    private var isFocused: Bool {
        guard let key = NSApp.keyWindow else { return false }
        return key === self || key.parent === self || key.sheetParent === self
    }

    /// Unfocused, the window shows only its title, text and count: no traffic lights, top pill or format toggle.
    private func updateFocus() {
        let focused = isFocused
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(button)?.isHidden = !focused
        }
        NotesWindowFocus.shared.isFocused = focused
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        Keymap.handle(event, keymap) || super.performKeyEquivalent(with: event)
    }

    func toggle() {
        guard NotesHotkey.togglesToHide(isVisible: isVisible, isFocused: isFocused) else {
            show()
            return
        }
        hide()
    }

    func show() {
        moveToPointerScreen()
        makeKeyAndOrderFront(nil)
        log.notice("notes.shown")
    }

    /// The window shows on the screen the user works on, the one under the pointer, as the launcher does.
    private func moveToPointerScreen() {
        guard let pointer = NSScreen.under(NSEvent.mouseLocation) else { return }
        let screens = NSScreen.screens.map { NotesFrame.Screen(frame: $0.frame, visible: $0.visibleFrame) }
        let active = NotesFrame.Screen(frame: pointer.frame, visible: pointer.visibleFrame)
        let target = NotesFrame.placed(frame, active: active, screens: screens)
        guard target != frame else { return }
        setFrame(target, display: false)
        log.notice("notes.moved to=\(NSStringFromRect(target), privacy: .public)")
    }

    func hide() {
        actionPanel?.dismiss()
        store.commitEditorEdit()
        Task { _ = await store.flushForCriticalTransition() }
        orderOut(nil)
        saveFrame()
        log.notice("notes.hidden")
    }

    /// On hide, on resize end and on quit, so a quit while the window shows keeps its place and size.
    private func saveFrame() {
        settings.windowOrigin = NSPoint(x: frame.minX, y: frame.maxY)
        settings.windowSize = frame.size
    }

    /// Create Note: a new empty note, or the current note when it is already empty.
    func createNote() {
        show()
        Keymap.runAction("new", keymap)
    }

    /// Search Notes: Browse Notes over the notes window, as ⌘P opens it.
    func searchNotes() {
        show()
        keymap.onOpenPanel("browse")
    }

    /// "Open Notes Settings" and ⌘,: the settings view of the action panel, the notes window shown first.
    func showSettings() {
        show()
        keymap.onOpenPanel("settings")
    }

    /// Escape with "Escape Key Loses Focus": the window stays, the previous app gets the keyboard back.
    private func resignFocus() {
        actionPanel?.dismiss()
        store.commitEditorEdit()
        Task { _ = await store.flushForCriticalTransition() }
        if NSApp.isActive {
            NSApp.deactivate()
        } else {
            resignKey()
            NSWorkspace.shared.frontmostApplication?.activate()
        }
    }

    /// Action ids the keymap leaves to the window: zoom, settings and auto-size.
    private func run(_ id: String) {
        if let change = Keymap.zoom(for: id, from: settings.zoom) {
            settings.zoom = change.zoom
            ToastCenter.shared.show(title: "\(change.toast, privacy: .public)", variant: .success)
        } else if id == "open-settings" {
            showSettings()
        } else if id == "toggle-auto-sizing" {
            autoSizer.toggle()
        } else if id == "create-quicklink" {
            store.commitEditorEdit()
            guard let note = store.currentNote else { return }
            onCreateQuicklink(Format.noteTitle(title: note.title, text: note.text), NoteLink.url(for: note.id))
        }
    }

    func windowDidResize(_ notification: Notification) {
        autoSizer.windowDidResize()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        saveFrame()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }
}
