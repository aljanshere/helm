import AppKit
import AVFoundation
import HelmCore
import os

/// The two-halves card of the Calculator row and of the Translate card: the input on the left, an arrow, and the
/// answer on the right. A Translate card adds a language chip under each half and a speaker at the top right.
final class CalculatorRowView: ListRowView {
    static let height: CGFloat = 124
    private static let messageFont = Tokens.inter(size: 15, weight: 400)
    /// From the row's center, 6 points under a 24-point line, so a chip stays put while a shorter message shows.
    private static let chipOffset: CGFloat = 22
    private static let speaker = AVSpeechSynthesizer()
    private static let log = Logger(subsystem: "com.aljan.helm", category: "translate")
    /// The languages with a voice, by base code; macOS has none for Azerbaijani. Empty until `loadVoices` lands.
    private static var voicedLanguages: Set<String> = []

    /// The first voice list takes about 200 ms, so it loads off the main thread at launch, never on a keystroke.
    static func loadVoices() {
        Task.detached(priority: .utility) {
            let voiced = Set(AVSpeechSynthesisVoice.speechVoices().map { String($0.language.prefix { $0 != "-" }) })
            await MainActor.run { voicedLanguages = voiced }
        }
    }

    private let expression = NSTextField(labelWithString: "")
    private let answer = NSTextField(labelWithString: "")
    private let note = NSTextField(labelWithString: "")
    private let arrow = NSImageView()
    private let sourceChip = LanguageChip(identifier: "helm.translate.source")
    private let targetChip = LanguageChip(identifier: "helm.translate.target")
    private let speak = HoverButton()
    private var spoken: (text: String, language: String)?

    override init() {
        super.init()
        arrow.image = NSImage(systemSymbolName: "arrow.right", accessibilityDescription: nil)
        arrow.contentTintColor = Tokens.textTertiary
        note.setAccessibilityIdentifier("helm.calculator.note")
        note.font = Tokens.inter(size: 13, weight: 400)
        note.textColor = Tokens.textSecondary
        note.alignment = .center
        note.lineBreakMode = .byTruncatingTail
        note.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        speak.image = NSImage(systemSymbolName: "speaker.wave.2", accessibilityDescription: "Speak Translation")
        speak.contentTintColor = Tokens.textSecondary
        speak.toolTip = "Speak Translation"
        speak.target = self
        speak.action = #selector(speakTranslation)
        speak.setAccessibilityIdentifier("helm.translate.speak")
        for view in [expression, arrow, answer, note, sourceChip, targetChip, speak] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        for label in [expression, answer] {
            // shortcut: size 24 is not measured; set the measured size once the Calculator row is measured.
            label.font = Tokens.inter(size: 24, weight: 400)
            label.lineBreakMode = .byTruncatingTail
            label.alignment = .center
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        arrow.setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            expression.widthAnchor.constraint(equalTo: answer.widthAnchor),
            arrow.centerXAnchor.constraint(equalTo: centerXAnchor),
            arrow.centerYAnchor.constraint(equalTo: centerYAnchor),
            expression.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Tokens.headerPadding),
            expression.trailingAnchor.constraint(equalTo: arrow.leadingAnchor, constant: -Tokens.headerPadding),
            expression.centerYAnchor.constraint(equalTo: centerYAnchor),
            answer.leadingAnchor.constraint(equalTo: arrow.trailingAnchor, constant: Tokens.headerPadding),
            answer.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.headerPadding),
            answer.centerYAnchor.constraint(equalTo: centerYAnchor),
            note.leadingAnchor.constraint(equalTo: answer.leadingAnchor),
            note.trailingAnchor.constraint(equalTo: answer.trailingAnchor),
            note.topAnchor.constraint(equalTo: answer.bottomAnchor, constant: 4),
            sourceChip.centerXAnchor.constraint(equalTo: expression.centerXAnchor),
            sourceChip.topAnchor.constraint(equalTo: centerYAnchor, constant: Self.chipOffset),
            targetChip.centerXAnchor.constraint(equalTo: answer.centerXAnchor),
            targetChip.topAnchor.constraint(equalTo: centerYAnchor, constant: Self.chipOffset),
            speak.topAnchor.constraint(equalTo: topAnchor, constant: Tokens.rowPadding),
            speak.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Tokens.rowPadding)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(expression text: String, result: CalcResult) {
        show(text, answer: result.answer, answerColor: Tokens.textPrimary, ids: "calculator", ("expression", "answer"))
        // ExchangeRate-API's terms for the open endpoint require this attribution wherever its rates show.
        let attribution: String? = if case .currency = result { "Rates by ExchangeRate-API" } else { nil }
        note.stringValue = [result.note, attribution].compactMap(\.self).joined(separator: " · ")
        note.isHidden = note.stringValue.isEmpty
        sourceChip.language = nil
        targetChip.language = nil
        spoken = nil
        speak.isHidden = true
    }

    /// A running translation shows "Translating…", and a failed one its message, in place of the translation.
    func configure(_ card: TranslationCard) {
        let (shown, color): (String, NSColor) = switch card.outcome {
        case .translated(let text, _, _): (text, Tokens.textPrimary)
        case .failed(let message): (message, Tokens.textSecondary)
        case .sameLanguage, nil: ("Translating…", Tokens.textTertiary)
        }
        show(card.query.text, answer: shown, answerColor: color, ids: "translate", ("text", "translation"))
        answer.font = card.translation == nil ? Self.messageFont : expression.font
        note.isHidden = true
        sourceChip.language = card.source?.name
        targetChip.language = card.query.target.name
        let voice = TranslationLanguage(code: card.query.target.systemCode)
        spoken = card.translation.map { ($0, voice.code) }
        speak.isHidden = spoken == nil || !Self.voicedLanguages.contains(voice.base)
    }

    private func show(
        _ text: String, answer shown: String, answerColor: NSColor, ids prefix: String, _ names: (String, String)
    ) {
        expression.stringValue = text
        answer.stringValue = shown
        expression.textColor = Tokens.textPrimary
        answer.textColor = answerColor
        answer.font = expression.font
        expression.setAccessibilityIdentifier("helm.\(prefix).\(names.0)")
        answer.setAccessibilityIdentifier("helm.\(prefix).\(names.1)")
    }

    @objc private func speakTranslation() {
        guard let spoken else { return }
        Self.speaker.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: spoken.text)
        utterance.voice = AVSpeechSynthesisVoice(language: spoken.language)
        Self.speaker.speak(utterance)
        Self.log.notice("translate.spoken language=\(spoken.language, privacy: .public)")
    }
}

/// The small rounded label that names a half's language, styled as a row's alias badge.
private final class LanguageChip: NSView {
    private static let padding: CGFloat = 6
    private let label = NSTextField(labelWithString: "")

    init(identifier: String) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6
        layer?.cornerCurve = .continuous
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: AliasBadge.height),
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.padding),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.padding),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityIdentifier(identifier)
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var language: String? {
        didSet {
            isHidden = language == nil
            label.attributedStringValue = NSAttributedString(string: language ?? "", attributes: Tokens.secondaryText)
            setAccessibilityValue(language)
        }
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Tokens.surface.cgColor
    }
}
