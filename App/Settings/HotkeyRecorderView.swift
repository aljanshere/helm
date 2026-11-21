import AppKit
import HelmCore
import SwiftUI

struct HotkeyRecorderView: NSViewRepresentable {
    let saved: KeyCombo?
    var accessibilityIdentifier = "helm.settings.hotkey"
    var focusesOnAppear = false
    var height = Tokens.fieldHeight
    /// The Settings look: a filled pill with no edge until it records, spelling its keys as text.
    var isFilled = false
    /// Returns false when the keys were refused, so the field goes back to the saved keys.
    let onSave: (KeyCombo?) -> Bool
    /// Gets why the recorder stopped on keys it never takes, such as Spotlight's ⌘Space.
    let onRefuse: (String) -> Void

    func makeNSView(context: Context) -> RecorderField {
        let field = RecorderField(saved: saved, height: height, isFilled: isFilled, onSave: onSave)
        field.onRefuse = { combo in
            onRefuse(HotkeyRefusal(recorderRefused: combo, systemShortcuts: SystemShortcuts.enabled()).message)
        }
        field.setAccessibilityIdentifier(accessibilityIdentifier)
        field.focusesOnAppear = focusesOnAppear
        return field
    }

    func updateNSView(_ field: RecorderField, context: Context) {
        field.show(saved: saved)
    }
}

/// Why the keys just recorded were refused, on a line under the recorder, which keeps showing the saved keys.
struct HotkeyRefusalText: View {
    let text: String?
    let id: String

    var body: some View {
        if let text {
            Text(text)
                .font(.caption)
                .foregroundStyle(.red)
                .accessibilityIdentifier(id)
        }
    }
}

final class RecorderField: NSView {
    static var onRecordingChange: (Bool) -> Void = { _ in }

    var onEscape: (() -> Void)?
    var onEnd: (() -> Void)?
    var onKey: () -> Void = {}
    var focusesOnAppear = false
    var onRefuse: (KeyCombo) -> Void = { _ in }

    private let onSave: (KeyCombo?) -> Bool
    private let height: CGFloat
    private let isFilled: Bool
    private let caps = NSStackView()
    private let placeholder = NSTextField(
        labelWithAttributedString: NSAttributedString(string: "Record Hotkey", attributes: Tokens.secondaryText)
    )
    private var model: HotkeyRecorderModel
    private var saveTimer: Timer?
    private var conflict: KeyCombo?
    private var isRecording = false
    private var keyObservers: [NSObjectProtocol] = []

    init(
        saved: KeyCombo?, height: CGFloat = Tokens.fieldHeight, isFilled: Bool = false,
        onSave: @escaping (KeyCombo?) -> Bool
    ) {
        model = HotkeyRecorderModel(saved: saved)
        self.height = height
        self.isFilled = isFilled
        self.onSave = onSave
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Tokens.fieldRadius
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
                view.centerYAnchor.constraint(equalTo: centerYAnchor),
                view.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -12)
            ])
        }
        render()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// A filled recorder is as wide as its keys, at least 80 points.
    override var intrinsicContentSize: NSSize {
        guard isFilled else { return NSSize(width: 140, height: height) }
        return NSSize(width: max(80, placeholder.fittingSize.width + 16), height: height)
    }

    override var acceptsFirstResponder: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let focused = window?.firstResponder === self
        let color = conflict != nil ? Tokens.red : focused ? Tokens.focusRing : Tokens.border
        layer?.borderColor = color.cgColor
        layer?.borderWidth = focused ? Tokens.focusRingWidth : isFilled && conflict == nil ? 0 : 1
        layer?.backgroundColor = (isFilled ? Tokens.pillFill(pressed: false, hovered: isHovered) : Tokens.selection5)
            .cgColor
    }

    private var isHovered = false {
        didSet { needsDisplay = true }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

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
        receive(.end)
        setRecording(false)
        return true
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        keyObservers.forEach(NotificationCenter.default.removeObserver)
        keyObservers = []
        guard let newWindow else {
            receive(.end)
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

    /// Counts recording fields, so one field stopping does not turn hotkeys back on while another still records.
    private static var recordingCount = 0

    private func setRecording(_ recording: Bool) {
        guard recording != isRecording else { return }
        isRecording = recording
        Self.recordingCount += recording ? 1 : -1
        if Self.recordingCount == (recording ? 1 : 0) { Self.onRecordingChange(recording) }
    }

    /// Takes a hotkey saved from outside the field, such as by a reset button, unless keys are pending.
    func show(saved: KeyCombo?) {
        guard saved != model.saved, model.candidate == nil else { return }
        model = HotkeyRecorderModel(saved: saved)
        conflict = nil
        render()
    }

    /// Shows the refused keys in red.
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
        // Tab and ⇧Tab alone are never hotkeys, so with no pending keys they move focus as in any form.
        if model.candidate == nil, combo == KeyCombo("tab") || combo == KeyCombo("shift+tab") {
            if combo.modifiers.isEmpty {
                window?.selectNextKeyView(self)
            } else {
                window?.selectPreviousKeyView(self)
            }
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
            onKey()
        }
        let previous = model.saved
        if model.receive(event, at: Date()), !onSave(model.saved) {
            model = HotkeyRecorderModel(saved: previous)
        }
        if let refused = model.refused { onRefuse(refused) }
        saveTimer?.invalidate()
        switch event {
        case .modifiers, .end: break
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
        let combo = KeyCombo(keyCode: shown.1 ?? 0, modifiers: shown.0)
        if isFilled {
            // The filled pill spells the keys as one line of text rather than keycaps.
            var keys = combo.description.split(separator: "+").map { Keycap.glyphs[String($0)] ?? $0.uppercased() }
            if shown.1 == nil { keys.removeLast() }
            placeholder.attributedStringValue = keys.isEmpty
                ? NSAttributedString(string: "Record Hotkey", attributes: Tokens.secondaryText)
                : NSAttributedString(
                    string: keys.joined(separator: " "),
                    attributes: conflict == nil ? Tokens.bodyText : Tokens.errorText
                )
        } else {
            var views = Keycap.caps(for: combo)
            if shown.1 == nil { views.removeLast() }
            caps.setViews(views, in: .center)
            placeholder.isHidden = !views.isEmpty
        }
        invalidateIntrinsicContentSize()
        needsDisplay = true
        setAccessibilityValue(
            conflict?.description ?? model.candidate?.description ?? model.saved?.description ?? ""
        )
    }
}
