import AppKit
import HelmCore

final class InlineHotkeyRecorder: NSView {
    enum Outcome {
        case saved
        case failed
        /// macOS keeps the keys, so there is nothing to overwrite.
        case refused(String)
        case taken(owner: String, canOverwrite: Bool)
    }

    static let height: CGFloat = 120
    private static let hint = "Press keys. ↵ saves, ⌫ clears."

    var onBack: () -> Void = {}
    var onOverwrite: (KeyCombo) -> Void = { _ in }

    private let recorder: RecorderField
    private let message = NSTextField(labelWithString: "")
    private let overwrite = NSButton(title: "Overwrite", target: nil, action: nil)
    private var pending: KeyCombo?

    init(itemTitle: String, hotkey: KeyCombo?, save: @escaping (KeyCombo?) -> Outcome) {
        var report: (KeyCombo?, Outcome) -> Bool = { _, _ in false }
        recorder = RecorderField(saved: hotkey) { combo in report(combo, save(combo)) }
        super.init(frame: .zero)
        report = { [unowned self] combo, outcome in show(outcome, for: combo) }
        recorder.setAccessibilityIdentifier("helm.actionPanel.hotkey")
        recorder.setAccessibilityLabel("Hotkey")
        recorder.onEnd = {}
        recorder.onRefuse = { [unowned self] combo in
            let refusal = HotkeyRefusal(recorderRefused: combo, systemShortcuts: SystemShortcuts.enabled())
            _ = show(.refused(refusal.message), for: combo)
        }
        recorder.onEscape = { [unowned self] in onBack() }
        recorder.onKey = { [unowned self] in
            pending = nil
            overwrite.isHidden = true
            showMessage(Self.hint, isError: false)
        }
        overwrite.target = self
        overwrite.action = #selector(overwritePressed)
        overwrite.bezelStyle = .push
        overwrite.isHidden = true
        overwrite.setAccessibilityIdentifier("helm.actionPanel.overwrite")
        message.setAccessibilityIdentifier("helm.actionPanel.hotkeyMessage")
        showMessage(Self.hint, isError: false)
        let title = NSTextField(labelWithAttributedString: NSAttributedString(
            string: "Set Hotkey for \(itemTitle)", attributes: Tokens.sectionText
        ))
        for subview in [title, recorder, message, overwrite] as [NSView] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            addSubview(subview)
        }
        let inset = Tokens.listPadding + Tokens.rowPadding
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: Tokens.sectionGapAbove + Tokens.listPadding),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            recorder.topAnchor.constraint(equalTo: title.bottomAnchor, constant: Tokens.sectionGapBelow),
            recorder.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            recorder.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            recorder.heightAnchor.constraint(equalToConstant: 32),
            message.topAnchor.constraint(equalTo: recorder.bottomAnchor, constant: Tokens.sectionGapBelow + 4),
            message.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            message.trailingAnchor.constraint(lessThanOrEqualTo: overwrite.leadingAnchor, constant: -Tokens.rowPadding),
            overwrite.centerYAnchor.constraint(equalTo: message.centerYAnchor),
            overwrite.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(recorder)
    }

    private func show(_ outcome: Outcome, for combo: KeyCombo?) -> Bool {
        switch outcome {
        case .saved:
            return true
        case .failed:
            showMessage("Failed to Save", isError: true)
            return false
        case .refused(let message):
            guard let combo else { return true }
            recorder.showConflict(combo)
            showMessage(message, isError: true)
            return false
        case .taken(let owner, let canOverwrite):
            guard let combo else { return true }
            pending = canOverwrite ? combo : nil
            recorder.showConflict(combo)
            showMessage("Used by \(owner)", isError: true)
            overwrite.isHidden = !canOverwrite
            return false
        }
    }

    private func showMessage(_ text: String, isError: Bool) {
        message.attributedStringValue = NSAttributedString(
            string: text, attributes: isError ? Tokens.errorText : Tokens.secondaryText
        )
    }

    @objc private func overwritePressed() {
        guard let pending else { return }
        onOverwrite(pending)
    }
}
