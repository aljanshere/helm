import AppKit
import NotesCore
import NotesUI
import SwiftUI

/// The action panel's own child window (panel.rs): borderless glass overlapping the notes window's bottom edge,
/// closed when it resigns key. The notes window never resizes for it.
final class NotesActionPanelWindow: NSPanel, NSWindowDelegate, GlassWindow {
    private let model = ActionPanelModel()
    private(set) var glassContent = NSView()
    let glassCornerRadius = Theme.panelRadius
    let clearGlass = ClearGlass.panel(popover: true)
    private let settings: NotesCore.Settings
    /// The content's last reported height at zoom 1, capped.
    private var height = ActionPanelView.maxHeight
    /// Set while `show` orders the panel in: a resign arriving then is not the user leaving the panel.
    private var isShowing = false
    /// The view the last `show` opened.
    private var shownView: String?
    /// The view the latest mouse-down closed, if it closed one. When that click is on the top button that opened
    /// this view, its action must leave the panel closed, so a second click toggles it. The next mouse-down
    /// replaces it: a mouse-up to clear it on never arrives after a click in the text, whose tracking loop takes it.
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
        glassContent = host
        showGlass()

        model.onClose = { [weak self] in self?.hide() }
        model.onAction = { [weak self] id in
            self?.hide()
            onAction(id)
        }
        // A click on the notes window leaves this panel key (it shares the parent's key state), so no resign closes it.
        NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self else { return event }
            let closes = parent != nil && event.window !== self
            closedByClick = closes ? shownView : nil
            if closes { hide() }
            return event
        }
    }

    override var canBecomeKey: Bool { true }

    /// The search field's selection takes Settings › Theme's accent.
    override func fieldEditor(_ createFlag: Bool, for object: Any?) -> NSText? {
        let editor = super.fieldEditor(createFlag, for: object)
        if let editor = editor as? NSTextView { Theme.applySelectionAccent(to: editor) }
        return editor
    }

    // AppKit's private hook, as popovers use it: while this child is key, the notes window keeps its key look, so
    // its traffic lights stay colored.
    @objc(_sharesParentKeyState) var sharesParentKeyState: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        model.handle(event) || super.performKeyEquivalent(with: event)
    }

    func show(_ view: String, over parent: NSWindow, context: ActionContext) {
        // A button acts on mouse-up, so only the click that closed this view is skipped, never a key press.
        guard view != closedByClick || NSApp.currentEvent?.type != .leftMouseUp else { return }
        shownView = view
        model.show(view, context: context)
        model.notesWindow = parent
        // Lays the new view out now so its height is reported before the frame is placed.
        contentView?.layoutSubtreeIfNeeded()
        setFrame(placement(over: parent), display: false)
        guard self.parent == nil else { return }
        isShowing = true
        ignoresMouseEvents = false
        Motion.fadeIn(self) {
            parent.addChildWindow(self, ordered: .above)
            makeKeyAndOrderFront(nil)
        }
        Task { [weak self] in
            self?.isShowing = false
            self?.focusSearchField()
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

    /// Detaches and fades out without refocusing the notes window: clicking another app must not take focus back. Its
    /// views reset once it is off screen, so the fade never shows them reset, unless a reopen cut the fade short.
    func dismiss() {
        guard let parent else { return }
        parent.removeChildWindow(self)
        ignoresMouseEvents = true
        Motion.fadeOut(self) { [weak self] in self?.model.reset() }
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
