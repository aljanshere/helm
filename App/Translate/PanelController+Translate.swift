import AppKit
import ErrorReports
import HelmCore

extension PanelController {
    func connectTranslator() {
        translator.known = { [unowned self] in search.translations[$0] }
        translator.onLand = { [unowned self] query, outcome in
            search.translations.store(outcome, for: query)
            guard navigation.top == nil, search.translateQuery(for: header.field.stringValue) == query else { return }
            showResults(keeping: results.pickedItem)
            results.displayIfNeeded()
        }
        let keychain = KeychainStore(service: Bundle.main.bundleIdentifier ?? "com.aljan.helm")
        let keyReads = SharedReads<String, String?>()
        let baseURLOverride = AIChatWindowController.Environment(ProcessInfo.processInfo.environment).baseURLOverride
        translator.aiProvider = { [unowned self] in
            await translationProvider(keychain: keychain, keyReads: keyReads, baseURLOverride: baseURLOverride)
        }
        translator.warm()
    }

    /// Translates the card root search shows. No card, as under a Calculator answer or on a pushed screen, stops a
    /// pending AI translation.
    func startTranslation(for sections: [ResultSection]) {
        let row = sections.first { $0.kind == .translate }?.rows.first
        let card: TranslationCard? = if case .translation(let card) = row?.kind { card } else { nil }
        translator.want(navigation.top == nil ? card?.query : nil)
    }

    /// The source chip opens ⌘K on the card straight in its Change Source Language list, so Esc steps back to the
    /// card's actions as after picking it from ⌘K.
    @objc func openSourceLanguages() {
        _ = results.select(RootItem.translationID)
        openActionPanel()
        let change = ItemAction.changeSourceLanguage.rawValue
        guard let action = actionList.rootActions.first(where: { $0.id == change }) else { return }
        actionList.run(action)
    }

    /// Translates the card's text again from `language`, through Apple when the pair is on this Mac, else the AI. The
    /// detected language goes back to detection instead.
    func pickSource(_ language: TranslationLanguage, for card: TranslationCard) {
        closeActionPanel()
        search.pickSource(language, for: card)
        log.notice("translate.source picked=\(language.code, privacy: .public)")
        showResults(keeping: results.pickedItem)
    }

    /// Read on each AI translation, so a model picked in Settings > AI applies to the next one. A translation that
    /// starts while the key's read waits on a keychain prompt shares that read.
    private func translationProvider(
        keychain: KeychainStore, keyReads: SharedReads<String, String?>, baseURLOverride: URL?
    ) async -> Result<any ChatProvider, AIProviderConfig.SetupError> {
        let providers = AIModelChoice.translationProviders(settings.value(.aiProviders))
        guard let choice = AIModelChoice.current(saved: settings.value(.translateModel), in: providers),
              let config = providers.first(where: { $0.id == choice.providerID }) else {
            return .failure(.init(message: "Add an AI Provider in Settings to Translate"))
        }
        do {
            let id = config.id
            let apiKey = try await keyReads.read(id) { try await keychain.key(for: id) }.value
            return .success(try config.provider(
                model: choice.model, apiKey: apiKey, baseURLOverride: baseURLOverride,
                claudeExecutable: URL(fileURLWithPath: "/usr/bin/false"), folder: URL(fileURLWithPath: "/")
            ))
        } catch let error as AIProviderConfig.SetupError {
            return .failure(error)
        } catch {
            // A replaced query shares the latest one's read, so only the latest logs its failure.
            if !Task.isCancelled { log.reportError("translate.key.read failed: \(error, privacy: .public)") }
            return .failure(.init(message: "Failed to Read the API Key"))
        }
    }
}
