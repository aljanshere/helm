import AppKit
import HelmCore
import os
import NotesCore
import NotesUI
import SwiftUI

final class NotesPanel: ClosablePanel, NSWindowDelegate, GlassWindow {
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
    private let shadowWindow = NotesShadowWindow()
    /// `hide` is fading the window out; it orders out when the fade ends unless a show came first.
    private var isHiding = false
    /// Waits for the drag's button to come up, then keeps the window inside the screen (`windowDidMove`).
    private var clampTask: Task<Void, Never>?
    var onCreateQuicklink: (_ name: String, _ link: String) -> Void = { _, _ in }
    /// The SwiftUI notes view, set once in `init`.
    private(set) var glassContent = NSView()
    let glassCornerRadius = Theme.windowRadius

    init(store: NoteStore, settings: NotesCore.Settings) {
        self.store = store
        self.settings = settings
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.initialSize(saved: settings.windowSize)),
            styleMask: NotesWindowStyle.mask,
            backing: .buffered,
            defer: false
        )
        NotesWindowStyle.apply(to: self)
        // The title names the window in the window list, where helmctl finds it.
        title = "Notes"
        // Shows and hides with a short fade (`fade`).
        animationBehavior = .none
        // `shadowWindow` draws the soft, wide shadow; the system shadow is tighter and darker.
        hasShadow = false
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
        onClose = { [weak self] in self?.hide() }

        let host = NSHostingView(rootView: NotesView(store: store, settings: settings) { [weak self] id in
            guard let self else { return }
            Keymap.runAction(id, keymap)
        } onOpenPanel: { [weak self] view in
            self?.keymap.onOpenPanel(view)
        } onContentChange: { [weak self] in
            self?.autoSizer.scheduleFit()
        })
        host.sizingOptions = []
        // SwiftUI drops clicks in the hidden title bar's safe area, so the top 32 points of the top buttons missed.
        host.safeAreaRegions = []
        glassContent = host
        showGlass()

        // The saved position is the window's top-left corner. At first use: centred, 20 pt below the menu bar.
        if let origin = settings.windowOrigin {
            setFrameTopLeftPoint(origin)
        } else if let visible = NSScreen.under(NSEvent.mouseLocation)?.visibleFrame {
            setFrameTopLeftPoint(NSPoint(x: visible.midX - frame.width / 2, y: visible.maxY - 20))
        }

        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveFrame() }
        }
    }

    /// The size the window had when last saved, or one line of text at first use, within the sizes a drag allows.
    private static func initialSize(saved: NSSize?) -> NSSize {
        let size = saved ?? NSSize(width: Theme.windowWidth, height: 181)
        let minimum = NotesWindowStyle.minSize
        return NSSize(
            width: min(max(size.width, minimum.width), NotesWindowStyle.maxSize.width),
            height: max(size.height, minimum.height)
        )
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
        guard NotesHotkey.togglesToHide(isVisible: isVisible && !isHiding, isFocused: isFocused) else {
            show()
            return
        }
        hide()
    }

    func show() {
        moveToPointerScreen()
        isHiding = false
        if !isVisible {
            alphaValue = 0
            shadowWindow.alphaValue = 0
        }
        makeKeyAndOrderFront(nil)
        if shadowWindow.parent == nil {
            shadowWindow.follow(frame)
            addChildWindow(shadowWindow, ordered: .below)
        }
        if alphaValue < 1 { fade(to: 1) }
        log.notice("notes.shown")
    }

    /// Show and hide both fade over 0.07 s, as measured on the reference.
    private func fade(to alpha: CGFloat, completion: (@Sendable () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.07
            animator().alphaValue = alpha
            shadowWindow.animator().alphaValue = alpha
        } completionHandler: { completion?() }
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
        saveFrame()
        isHiding = true
        fade(to: 0) { [weak self] in
            MainActor.assumeIsolated {
                // A show during the fade cancels the hide.
                guard let self, self.isHiding else { return }
                self.isHiding = false
                self.removeChildWindow(self.shadowWindow)
                self.shadowWindow.orderOut(nil)
                self.orderOut(nil)
            }
        }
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
        } else if id == "close-window" {
            hide()
        } else if id == "toggle-auto-sizing" {
            autoSizer.toggle()
            ToastCenter.shared.show(
                title: WindowAutoSize.isEnabled ? "Dynamic height on" : "Dynamic height off", variant: .success,
                symbol: "arrow.up.and.down"
            )
        } else if id == "create-quicklink" {
            store.commitEditorEdit()
            guard let note = store.currentNote else { return }
            onCreateQuicklink(Format.noteTitle(title: note.title, text: note.text), NoteLink.url(for: note.id))
        }
    }

    func windowDidResize(_ notification: Notification) {
        shadowWindow.follow(frame)
        autoSizer.windowDidResize()
    }

    /// A drag into the Dock leaves the window where AppKit's frame no longer says (issue #8), and its bottom bar off
    /// screen, so the ⌘K panel and the popovers opened off screen. Once the button is up, the window moves fully
    /// inside the visible frame, as the launcher's drag keeps it, which also gives AppKit and the screen one frame.
    /// The window server drags the window itself and Helm gets no mouse-up, so the button is polled.
    func windowDidMove(_ notification: Notification) {
        guard clampTask == nil else { return }
        clampTask = Task { [weak self] in
            while NSEvent.pressedMouseButtons != 0 { try? await Task.sleep(for: .milliseconds(50)) }
            self?.clampTask = nil
            self?.keepInsideScreen()
        }
    }

    private func keepInsideScreen() {
        guard let visible = screen?.visibleFrame else { return }
        let inside = PanelFrame.clamped(frame, to: visible)
        guard inside != frame else { return }
        setFrame(inside, display: false)
        log.notice("notes.clamped to=\(NSStringFromRect(inside), privacy: .public)")
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        saveFrame()
    }
}
