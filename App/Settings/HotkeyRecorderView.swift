import AppKit
import HelmCore
import SwiftUI

struct HotkeyRecorderView: NSViewRepresentable {
    let saved: KeyCombo?
    var accessibilityIdentifier = "helm.settings.hotkey"
    let onSave: (KeyCombo?) -> Bool

    func makeNSView(context: Context) -> RecorderField {
        let field = RecorderField(saved: saved, onSave: onSave)
        field.setAccessibilityIdentifier(accessibilityIdentifier)
        return field
    }

    func updateNSView(_ field: RecorderField, context: Context) {}
}

final class RecorderField: NSView {
    /// Told when any recorder starts or stops taking keys, so Helm can pause its own hotkeys meanwhile.
    static var onRecordingChange: (Bool) -> Void = { _ in }

    /// Esc with no pending keys. When set, the recorder hands Esc here instead of dropping focus.
    var onEscape: (() -> Void)?
    /// When set, the recorder keeps focus after it saves or refuses keys and calls this instead.
    var onEnd: (() -> Void)?

    private let onSave: (KeyCombo?) -> Bool
    private let caps = NSStackView()
    private let placeholder = NSTextField(
        labelWithAttributedString: NSAttributedString(string: "Record Hotkey", attributes: Tokens.secondaryText)
    )
    private var model: HotkeyRecorderModel
    private var saveTimer: Timer?
    private var conflict: KeyCombo?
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
        for view in [caps, placeholder] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            NSLayoutConstraint.activate([
                view.centerXAnchor.constraint(equalTo: centerXAnchor),
                view.centerYAnchor.constraint(equalTo: centerYAnchor)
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

    private func setRecording(_ recording: Bool) {
        guard recording != isRecording else { return }
        isRecording = recording
        Self.onRecordingChange(recording)
    }

    /// Shows keys another hotkey owns in red until the next key.
    func showConflict(_ combo: KeyCombo) {
        conflict = combo
        render()
    }

    override func keyDown(with event: NSEvent) {
        let combo = KeyCombo(event: event)
        if let onEscape, combo == KeyCombo("esc"), model.candidate == nil {
            onEscape()
            return
        }
        receive(.key(combo))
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
        if case .key = event { conflict = nil }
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
        caps.setViews(views, in: .center)
        placeholder.isHidden = !views.isEmpty
        needsDisplay = true
        setAccessibilityValue(conflict?.description ?? model.candidate?.description ?? model.saved?.description ?? "")
    }
}
