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

    init(store: NoteStore, settings: NotesCore.Settings) {
        self.store = store
        self.settings = settings
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 442),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // The hidden title names the window in the window list, where helmctl finds it.
        title = "Notes"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        delegate = self

        let host = NSHostingView(rootView: NotesView(store: store, settings: settings) { [weak self] in
            guard let self else { return }
            Keymap.runAction("format-link", keymap)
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
    }

    override var canBecomeKey: Bool { true }

    /// The notes window, or its ⌘K panel, popover or sheet, has the keyboard.
    private var isFocused: Bool {
        guard let key = NSApp.keyWindow else { return false }
        return key === self || key.parent === self || key.sheetParent === self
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
        makeKeyAndOrderFront(nil)
        log.notice("notes.shown")
    }

    func hide() {
        actionPanel?.dismiss()
        store.commitEditorEdit()
        Task { _ = await store.flushForCriticalTransition() }
        orderOut(nil)
        settings.windowOrigin = NSPoint(x: frame.minX, y: frame.maxY)
        log.notice("notes.hidden")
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

    /// Status item "Settings…" and ⌘,: the sheet on the notes window, shown first if hidden.
    func showSettings() {
        if !isVisible { makeKeyAndOrderFront(nil) }
        NotificationCenter.default.post(name: .settingsOpen, object: nil)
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
            ToastCenter.shared.show(title: change.toast, variant: .success)
        } else if id == "open-settings" {
            showSettings()
        } else if id == "toggle-auto-sizing" {
            autoSizer.toggle()
        }
    }

    func windowDidResize(_ notification: Notification) {
        autoSizer.windowDidResize()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        hide()
        return false
    }
}
