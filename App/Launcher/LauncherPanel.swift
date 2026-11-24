import AppKit
import HelmCore
import NotesUI

final class LauncherPanel: NSPanel, GlassWindow {
    let surface = NSView()
    var onShortcut: (Shortcut) -> Bool = { _ in false }
    var onNumber: (Int) -> Bool = { _ in false }
    var onNumberHints: (Bool) -> Void = { _ in }
    var onDrag: () -> Void = {}
    private(set) var markedRangeAtKeyDown: NSRange?
    private var isShaking = false
    var glassContent: NSView { surface }
    let glassCornerRadius = Tokens.windowRadius

    init() {
        super.init(
            contentRect: NSRect(origin: .zero, size: PanelFrame.size),
            styleMask: [.titled, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .modalPanel
        collectionBehavior = [.transient, .ignoresCycle, .canJoinAllApplications]
        tabbingMode = .disallowed
        isMovable = false
        isMovableByWindowBackground = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(button)?.isHidden = true
        }
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        canHide = false
        alphaValue = 0
        ignoresMouseEvents = true
        showGlass()
        // The content keeps the full panel's height pinned to the top, so the compact panel shows its search bar
        // and resizing never lays the content out again.
        surface.autoresizingMask = [.width, .minYMargin]
        watchCommandKey()
    }

    /// The caret is the text color: an accent caret made the first key of each launcher query about 5 ms slower at
    /// p95 [V m1-desk]. The selection takes Settings › Theme's accent.
    override func fieldEditor(_ createFlag: Bool, for object: Any?) -> NSText? {
        let editor = super.fieldEditor(createFlag, for: object)
        guard let editor = editor as? NSTextView else { return editor }
        editor.insertionPointColor = Tokens.textPrimary
        Theme.applySelectionAccent(to: editor)
        return editor
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    /// The launcher is never main, so without this its edge, shadow, and footer glass change while a child is key.
    @objc(hasKeyAppearance) var hasKeyAppearance: Bool { keepsKeyLook }

    /// System uptime of the last show, the clock of `NSEvent.timestamp`.
    private(set) var shownAt: TimeInterval = 0

    override func makeKeyAndOrderFront(_ sender: Any?) {
        shownAt = ProcessInfo.processInfo.systemUptime
        super.makeKeyAndOrderFront(sender)
    }

    override func sendEvent(_ event: NSEvent) {
        // A press while ⌘K shows only closes ⌘K, which closes once it resigns key to the launcher.
        if event.type == .leftMouseDown, childWindows?.contains(where: { $0 is ActionPanelWindow }) == true {
            makeKey()
            return
        }
        if event.type == .leftMouseDown, startsDrag(at: event.locationInWindow) { return onDrag() }
        if event.type == .keyDown {
            let editor = firstResponder as? NSTextView
            markedRangeAtKeyDown = editor?.hasMarkedText() == true ? editor?.markedRange() : nil
        }
        super.sendEvent(event)
    }

    /// Watches keys before AppKit routes them, because a ⌘ chord a key equivalent or the menu takes never reaches
    /// `sendEvent`.
    private func watchCommandKey() {
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            let flags = event.modifierFlags.intersection([.shift, .control, .option, .command])
            let alone = event.type == .flagsChanged && flags == .command
            MainActor.assumeIsolated {
                guard let self else { return }
                self.holdCommand(alone: alone && self.isKeyWindow)
            }
            return event
        }
    }

    /// ⌘ held alone for 0.25 s shows the ⌘1 to ⌘9 numbers. A chord such as ⌘K or ⌘↵ presses its key well inside
    /// that, so it does not flash them. Any key, another modifier, or ⌘'s release hides them.
    private func holdCommand(alone: Bool) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(showNumberHints), object: nil)
        if alone {
            perform(#selector(showNumberHints), with: nil, afterDelay: 0.25)
        } else {
            onNumberHints(false)
        }
    }

    @objc private func showNumberHints() {
        onNumberHints(true)
    }

    override func becomeKey() {
        super.becomeKey()
        updateCaret()
    }

    override func resignKey() {
        super.resignKey()
        holdCommand(alone: false)
        updateCaret()
    }

    /// The search bar and the bottom bar move the panel, unless what is under the pointer takes the click.
    private func startsDrag(at point: NSPoint) -> Bool {
        let height = surface.convert(point, from: nil).y
        guard height < Tokens.footerHeight || height > surface.bounds.height - Tokens.headerHeight,
              let hit = contentView?.hitTest(point)
        else { return false }
        return !sequence(first: hit, next: \.superview).contains { Self.takesClick($0, at: point) }
    }

    private static func takesClick(_ view: NSView, at point: NSPoint) -> Bool {
        switch view {
        case let table as NSTableView: table.row(at: table.convert(point, from: nil)) >= 0
        case let grid as NSCollectionView: grid.indexPathForItem(at: grid.convert(point, from: nil)) != nil
        case let field as NSTextField: field.isEditable || field.isSelectable
        case is NSImageView: false
        case is NSControl, is NSText, is PickerButton: true
        default: false
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let composing = (firstResponder as? NSTextView)?.hasMarkedText() == true
        let keys = KeyCombo(event: event)
        if !composing, let number = ShortcutTable.number(for: keys), onNumber(number) { return true }
        let shortcut = ShortcutTable.shortcut(for: keys)
        guard !composing, let shortcut, onShortcut(shortcut) else { return super.performKeyEquivalent(with: event) }
        return true
    }

    /// Moves the panel ±12 points and back over 0.3 s. A shake that starts during one is ignored, because the origin
    /// it would rest at is still moving.
    func shake() {
        guard !isShaking else { return }
        isShaking = true
        let origin = frame.origin
        let animation = CAKeyframeAnimation()
        animation.values = [0, -12, 12, -8, 8, -4, 4, 0].map { NSValue(point: NSPoint(x: origin.x + $0, y: origin.y)) }
        animation.duration = 0.3
        animations = ["frameOrigin": animation]
        NSAnimationContext.runAnimationGroup { context in
            context.duration = animation.duration
            animator().setFrameOrigin(origin)
        } completionHandler: { [weak self] in
            self?.isShaking = false
        }
    }
}

extension KeyCombo {
    init(event: NSEvent) {
        let flags = event.modifierFlags
        let pairs: [(NSEvent.ModifierFlags, Modifiers)] = [(.control, .ctrl), (.option, .opt), (.shift, .shift),
                                                           (.command, .cmd)]
        let modifiers = pairs.filter { flags.contains($0.0) }.reduce(into: Modifiers()) { $0.insert($1.1) }
        self.init(keyCode: event.keyCode, modifiers: modifiers)
    }
}
