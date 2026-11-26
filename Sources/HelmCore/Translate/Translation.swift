import Foundation
import NaturalLanguage

/// Who translates a card: Apple Translation on this Mac, or the AI model picked for Translate in Settings.
public enum TranslationEngine: String, Sendable {
    case apple, aiModel

    /// Apple translates only a pair whose languages are on this Mac. A text in no known language, Azerbaijani, and
    /// every pair Apple lacks or has not downloaded go to the AI.
    public static func pick(source: TranslationLanguage?, appleInstalled: Bool) -> TranslationEngine {
        source != nil && appleInstalled ? .apple : .aiModel
    }
}

public enum TranslationOutcome: Equatable, Sendable {
    case translated(String, source: TranslationLanguage?, engine: TranslationEngine)
    /// The text is in the target language already, so no card shows.
    case sameLanguage
    /// The message the card shows instead of a translation.
    case failed(String)
}

/// The inline Translate card. A nil outcome is a translation still running.
public struct TranslationCard: Sendable {
    public let query: TranslateQuery
    public let outcome: TranslationOutcome?
    /// The language detection found for the text, which the source list marks, also once the user picked another.
    public let detected: TranslationLanguage?

    public init(query: TranslateQuery, outcome: TranslationOutcome?, detected: TranslationLanguage? = nil) {
        self.query = query
        self.outcome = outcome
        self.detected = detected
    }

    public var translation: String? {
        if case .translated(let text, _, _) = outcome { text } else { nil }
    }

    /// The picked source shows at once, before its translation lands.
    public var source: TranslationLanguage? {
        if let picked = query.source { return picked }
        if case .translated(_, let source, _) = outcome { return source }
        return nil
    }
}

extension TranslateQuery {
    /// The system prompt of an AI translation; the text itself is the user turn. A picked source is named, so the
    /// model does not guess it again.
    public var aiInstructions: String {
        let from = source.map { " from \($0.name)" } ?? ""
        return """
            Translate the user's message\(from) into \(target.name). Reply with the translation only: no quotes, \
            notes, or other text.
            """
    }
}

public enum LanguageDetector {
    /// The recognizer's own best guesses, which keep this weight in the hints against 1 for each of the Mac's
    /// languages. Measured: 0.1 left "turkish salam" Indonesian, and 0.001 also turned a whole French sentence
    /// English; at 0.01 short, unclear text leans to the Mac's languages and a clear German sentence stays German.
    static let guessWeight = 0.01
    /// A hint for every language made the recognizer's answer change from one run to the next, so only this many of
    /// its guesses join the Mac's languages.
    static let guessCount = 5
    /// A guess this sure keeps its language. Measured: mixed text the hints should turn reached 0.914 ("say merhaba"),
    /// and whole sentences in one language, also with an English word in them, read 0.998 and up.
    static let clearGuess = 0.95

    /// `NLLanguageRecognizer` knows no Azerbaijani and reads it as Turkish, so a text with `ə` is Azerbaijani first.
    /// `preferred` are the Mac's languages in Language & Region. The recognizer leans toward them only when its own
    /// guess is unclear and a word of the text reads as one of them, as "turkish" does in "turkish salam": a lone
    /// "bonjour" is less sure than "turkish salam" and still French. A lean that lands on `target` is dropped, because
    /// the card would then hide as already translated.
    public static func language(
        of text: String, preferring preferred: [String] = Locale.preferredLanguages,
        target: TranslationLanguage? = nil
    ) -> TranslationLanguage? {
        if text.contains(where: { $0 == "ə" || $0 == "Ə" }) { return .azerbaijani }
        let guesser = NLLanguageRecognizer()
        guesser.processString(text)
        guard let guess = guesser.dominantLanguage, guess != .undetermined else { return nil }
        let guessed = TranslationLanguage(code: guess.rawValue)
        let guesses = guesser.languageHypotheses(withMaximum: guessCount)
        let mine = recognizerLanguages(preferred)
        guard guesses[guess, default: 0] < clearGuess, hasWord(in: text, from: mine) else { return guessed }
        var hints = guesses.mapValues { _ in guessWeight }
        for language in mine { hints[language] = 1 }
        let recognizer = NLLanguageRecognizer()
        recognizer.languageHints = hints
        recognizer.processString(text)
        guard let leaned = recognizer.dominantLanguage, leaned != .undetermined else { return guessed }
        let language = TranslationLanguage(code: leaned.rawValue)
        return language.base == target?.base ? guessed : language
    }

    private static func hasWord(in text: String, from languages: [NLLanguage]) -> Bool {
        text.split(whereSeparator: \.isWhitespace).contains { word in
            let recognizer = NLLanguageRecognizer()
            recognizer.processString(String(word))
            return recognizer.dominantLanguage.map(languages.contains) ?? false
        }
    }

    /// The recognizer's names for locale identifiers: `en-US` is `en`, and Chinese keeps its script, `zh-Hans`.
    static func recognizerLanguages(_ identifiers: [String]) -> [NLLanguage] {
        identifiers.compactMap { identifier in
            let language = Locale.Language(identifier: identifier)
            guard let code = language.languageCode?.identifier else { return nil }
            guard code == "zh" else { return NLLanguage(code) }
            let script = Locale.Language(identifier: language.maximalIdentifier).script
            return script.map { NLLanguage("zh-\($0.identifier)") }
        }
    }
}

/// The outcomes of recent queries, so typing back to an earlier query shows its card at once. The oldest go first.
public struct TranslationCache: Sendable {
    static let limit = 100
    private var outcomes: [TranslateQuery: TranslationOutcome] = [:]
    private var order: [TranslateQuery] = []

    public init() {}

    public subscript(query: TranslateQuery) -> TranslationOutcome? { outcomes[query] }

    public mutating func store(_ outcome: TranslationOutcome, for query: TranslateQuery) {
        if outcomes.updateValue(outcome, forKey: query) == nil { order.append(query) }
        guard order.count > Self.limit else { return }
        outcomes[order.removeFirst()] = nil
    }
}
