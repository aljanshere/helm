import AppKit
import HelmCore
import SwiftUI

struct HotkeyRecorderView: NSViewRepresentable {
    let saved: KeyCombo?
    var accessibilityIdentifier = "helm.settings.hotkey"
    var focusesOnAppear = false
    /// Returns why the keys were refused, such as "Used by Safari", or nil once they are saved.
    let onSave: (KeyCombo?) -> String?

    func makeNSView(context: Context) -> RecorderField {
        var refuse: (KeyCombo, String) -> Void = { _, _ in }
        let field = RecorderField(saved: saved) { combo in
            guard let reason = onSave(combo) else { return true }
            if let combo { refuse(combo, reason) }
            return false
        }
        refuse = { [unowned field] combo, reason in field.showConflict(combo, reason: reason) }
        field.setAccessibilityIdentifier(accessibilityIdentifier)
        field.focusesOnAppear = focusesOnAppear
        return field
    }

    func updateNSView(_ field: RecorderField, context: Context) {}
}

final class RecorderField: NSView {
    static var onRecordingChange: (Bool) -> Void = { _ in }

    var onEscape: (() -> Void)?
    var onEnd: (() -> Void)?
    var onKey: () -> Void = {}
    var focusesOnAppear = false

    private let onSave: (KeyCombo?) -> Bool
    private let caps = NSStackView()
    private let placeholder = NSTextField(
        labelWithAttributedString: NSAttributedString(string: "Record Hotkey", attributes: Tokens.secondaryText)
    )
    private let refusal = NSTextField(labelWithString: "")
    private var model: HotkeyRecorderModel
    private var saveTimer: Timer?
    private var conflict: KeyCombo?
    private var reason: String?
    private var isRecording = false
    private var keyObservers: [NSObjectProtocol] = []

    init(saved: KeyCombo?, onSave: @escaping (KeyCombo?) -> Bool) {
        model = HotkeyRecorderModel(saved: saved)
        self.onSave = onSave
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.borderWidth = 1
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Helm Hotkey")
        setAccessibilityIdentifier("helm.settings.hotkey")
        caps.spacing = 4
        refusal.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for view in [caps, placeholder, refusal] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            NSLayoutConstraint.activate([
                view.centerXAnchor.constraint(equalTo: centerXAnchor),
                view.centerYAnchor.constraint(equalTo: centerYAnchor),
                view.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -12)
            ])
        }
        render()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var intrinsicContentSize: NSSize { NSSize(width: 140, height: 28) }

    override var acceptsFirstResponder: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let focused = window?.firstResponder === self
        let color = conflict != nil ? Tokens.red : focused ? NSColor.controlAccentColor : Tokens.border
        layer?.borderColor = color.cgColor
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
    }

    /// A click on the keycaps or the message lands on the field, so a table cell asks the field, not a label.
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    /// A table lets only its own controls take focus from a click, so the Commands page's recorder cells say yes here.
    override func validateProposedFirstResponder(_ responder: NSResponder, for event: NSEvent?) -> Bool {
        true
    }

    override func becomeFirstResponder() -> Bool {
        needsDisplay = true
        setRecording(window?.isKeyWindow == true)
        return true
    }

    override func resignFirstResponder() -> Bool {
        needsDisplay = true
        setRecording(false)
        return true
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        keyObservers.forEach(NotificationCenter.default.removeObserver)
        keyObservers = []
        guard let newWindow else {
            saveTimer?.invalidate()
            setRecording(false)
            return
        }
        keyObservers = [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: newWindow, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.setRecording(newWindow.isKeyWindow && newWindow.firstResponder === self)
                }
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard focusesOnAppear else { return }
        // SwiftUI settles its own focus after it adds the view, so the field asks on the next turn.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            window?.makeFirstResponder(self)
        }
    }

    private func setRecording(_ recording: Bool) {
        guard recording != isRecording else { return }
        isRecording = recording
        Self.onRecordingChange(recording)
    }

    /// Shows the refused keys in red, and `reason` in their place when the field has no message line of its own.
    func showConflict(_ combo: KeyCombo, reason: String? = nil) {
        conflict = combo
        self.reason = reason
        render()
    }

    override func keyDown(with event: NSEvent) {
        let combo = KeyCombo(event: event)
        if let onEscape, combo == KeyCombo("esc"), model.candidate == nil {
            onEscape()
            return
        }
        let passesOn = [KeyCombo("return"), KeyCombo("esc")].contains(combo) && model.candidate == nil
        receive(.key(combo))
        // ↵ and Esc with no pending keys only end recording, so the window's Continue or Skip button takes them too.
        if passesOn { _ = window?.performKeyEquivalent(with: event) }
    }

    /// ⌘ keys arrive here before `keyDown`, and the main menu would take ⌘, and ⌘Q otherwise.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard window?.firstResponder === self else { return false }
        receive(.key(KeyCombo(event: event)))
        return true
    }

    override func flagsChanged(with event: NSEvent) {
        receive(.modifiers(KeyCombo(event: event).modifiers))
    }

    private func receive(_ event: HotkeyRecorderModel.Event) {
        if case .key = event {
            conflict = nil
            reason = nil
            onKey()
        }
        let previous = model.saved
        if model.receive(event, at: Date()), !onSave(model.saved) {
            model = HotkeyRecorderModel(saved: previous)
        }
        saveTimer?.invalidate()
        switch event {
        case .modifiers: break
        case .key, .tick: if model.candidate == nil { endRecording() }
        }
        if let saveAt = model.saveAt {
            let timer = Timer(fire: saveAt, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.receive(.tick) }
            }
            RunLoop.main.add(timer, forMode: .common)
            saveTimer = timer
        }
        render()
    }

    /// Gives up focus, so ⌘W and ⌘Q reach the window and the main menu again.
    private func endRecording() {
        guard let onEnd else {
            window?.makeFirstResponder(nil)
            return
        }
        onEnd()
    }

    private func render() {
        let shown = conflict.map { ($0.modifiers, Optional($0.keyCode)) } ?? model.shown
        var views = Keycap.caps(for: KeyCombo(keyCode: shown.1 ?? 0, modifiers: shown.0))
        if shown.1 == nil { views.removeLast() }
        if reason != nil { views = [] }
        caps.setViews(views, in: .center)
        refusal.attributedStringValue = NSAttributedString(string: reason ?? "", attributes: Tokens.errorText)
        refusal.isHidden = reason == nil
        placeholder.isHidden = !views.isEmpty || reason != nil
        toolTip = reason
        needsDisplay = true
        setAccessibilityValue(
            reason ?? conflict?.description ?? model.candidate?.description ?? model.saved?.description ?? ""
        )
    }
}
