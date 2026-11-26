/// The searchable list the Translate card's source chip and its Change Source Language action open in the action
/// panel. Its search matches a name and a code, so "aze" and "az" both find Azerbaijani.
public enum SourceLanguages {
    static let idPrefix = "sourceLanguage:"

    /// Every listed language but the target's, which no text is translated from; the detected one says so.
    public static func actions(for card: TranslationCard) -> [Action] {
        TranslationLanguage.listed.filter { $0.base != card.query.target.base }.map { language in
            let title = language == card.detected ? "\(language.name) (Detected)" : language.name
            return Action(id: idPrefix + language.code, title: title, keywords: [language.code])
        }
    }

    /// The language a row of `actions(for:)` picks, nil for any other action.
    public static func language(picking actionID: String) -> TranslationLanguage? {
        guard actionID.hasPrefix(idPrefix) else { return nil }
        let code = actionID.dropFirst(idPrefix.count)
        return TranslationLanguage.listed.first { $0.code == code }
    }
}
