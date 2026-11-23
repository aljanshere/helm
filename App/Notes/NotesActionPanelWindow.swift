import AppKit
import NotesCore
import NotesUI
import SwiftUI

/// The action panel's own child window (panel.rs): borderless glass overlapping the notes window's bottom edge,
/// closed when it resigns key. The notes window never resizes for it.
final class NotesActionPanelWindow: NSPanel, NSWindowDelegate {
    private let model = ActionPanelModel()
    private let settings: NotesCore.Settings
    /// The content's last reported height at zoom 1, capped.
    private var height = ActionPanelView.maxHeight
    /// Set while `show` orders the panel in: a resign arriving then is not the user leaving the panel.
    private var isShowing = false
    /// The local mouse-down monitor while the panel shows.
    private var clickOutside: Any?
    /// The view the last `show` opened.
    private var shownView: String?
    /// The view a mouse-down outside the panel closed, until that click ends: when the click was on the top button
    /// that opened this view, its action must leave the panel closed, so a second click toggles it.
    private var closedByClick: String?

    /// `onAction` runs a leaf action in the notes window once the panel is hidden.
    init(store: NoteStore, settings: NotesCore.Settings, onAction: @escaping (String) -> Void) {
        self.settings = settings
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: ActionPanelView.width, height: ActionPanelView.maxHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        delegate = self

        let host = NSHostingView(
            rootView: ActionPanelView(model: model, store: store, settings: settings) { [weak self] in
                self?.apply(height: $0)
            }
            .zoomed(by: settings)
        )
        host.sizingOptions = []
        contentView = PanelSurface(cornerRadius: Theme.panelRadius, content: host, popover: true)

        model.onClose = { [weak self] in self?.hide() }
        model.onAction = { [weak self] id in
            self?.hide()
            onAction(id)
        }
    }

    override var canBecomeKey: Bool { true }

    // AppKit's private hook, as popovers use it: while this child is key, the notes window keeps its key look, so
    // its traffic lights stay colored.
    @objc(_sharesParentKeyState) var sharesParentKeyState: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        model.handle(event) || super.performKeyEquivalent(with: event)
    }

    func show(_ view: String, over parent: NSWindow, context: ActionContext) {
        guard view != closedByClick else { return }
        shownView = view
        model.show(view, context: context)
        model.notesWindow = parent
        // Lays the new view out now so its height is reported before the frame is placed.
        contentView?.layoutSubtreeIfNeeded()
        setFrame(placement(over: parent), display: false)
        guard !isVisible else { return }
        isShowing = true
        // A click on the notes window leaves this panel key (it shares the parent's key state), so no resign closes it.
        clickOutside = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            if let self, event.window !== self {
                closedByClick = shownView
                hide()
                forgetClosedViewWhenTheClickEnds()
            }
            return event
        }
        // It closes in one frame: closing resets its views, which a fade would show.
        Motion.fadeIn(self) {
            parent.addChildWindow(self, ordered: .above)
            makeKeyAndOrderFront(nil)
        }
        Task { [weak self] in
            self?.isShowing = false
            self?.focusSearchField()
        }
    }

    /// A button acts on mouse-up, so the closed view is forgotten on the turn after it.
    private func forgetClosedViewWhenTheClickEnds() {
        var monitor: Any?
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            monitor.map(NSEvent.removeMonitor)
            DispatchQueue.main.async { self?.closedByClick = nil }
            return event
        }
    }

    /// The search field's `onAppear` focus runs in the layout pass above, before the panel is key, and SwiftUI drops
    /// it there, so the keys would reach no field.
    private func focusSearchField() {
        guard let field = contentView.flatMap(Self.editableField) else { return }
        makeFirstResponder(field)
    }

    private static func editableField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.isEditable { return field }
        return view.subviews.lazy.compactMap(editableField).first
    }

    /// Esc on the first view, ⌘K, or a chosen action: the notes window becomes key again (panel.rs `panel_hide`).
    func hide() {
        parent?.makeKey()
        dismiss()
    }

    /// Detaches and hides without refocusing the notes window: clicking another app must not take focus back.
    func dismiss() {
        guard isVisible else { return }
        clickOutside.map(NSEvent.removeMonitor)
        clickOutside = nil
        parent?.removeChildWindow(self)
        orderOut(nil)
        model.reset()
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !isShowing else { return }
        dismiss()
    }

    /// 320×420 at zoom 1 (ActionPanel.tsx), scaled like its content.
    private var zoom: CGFloat {
        CGFloat(settings.zoom)
    }

    /// Keeps the top edge (and so the search field) in place while the content grows or shrinks.
    private func apply(height: CGFloat) {
        self.height = min(height, ActionPanelView.maxHeight)
        guard isVisible else { return }
        // Not from inside the hosting view's layout pass: there AppKit's constraint pass resizes the window from a
        // stale size and moves the top edge.
        Task { [weak self] in self?.fitHeight() }
    }

    private func fitHeight() {
        guard isVisible, let parent else { return }
        let placement = placement(over: parent)
        guard frame != placement else { return }
        setFrame(placement, display: true)
    }

    private func placement(over parent: NSWindow) -> NSRect {
        let size = NSSize(width: ActionPanelView.width * zoom, height: height * zoom)
        // A visible notes window is always on a screen; AppKit keeps titled windows there.
        let screen = parent.screen?.visibleFrame ?? parent.frame
        return ActionPanelView.frame(for: parent.frame, size: size, zoom: zoom, screen: screen)
    }
}
