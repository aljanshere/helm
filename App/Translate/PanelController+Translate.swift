import AppKit
import ErrorReports
import HelmCore

extension PanelController {
    func connectTranslator() {
        translator.known = { [unowned self] in search.translations[$0] }
        translator.onLand = { [unowned self] query, outcome in
            search.translations.store(outcome, for: query)
            guard navigation.top == nil, TranslateQuery(header.field.stringValue) == query else { return }
            showResults(keeping: results.pickedItem)
            results.displayIfNeeded()
        }
        let keychain = KeychainStore(service: Bundle.main.bundleIdentifier ?? "com.aljan.helm")
        let baseURLOverride = AIChatWindowController.Environment(ProcessInfo.processInfo.environment).baseURLOverride
        translator.aiProvider = { [unowned self] in
            translationProvider(keychain: keychain, baseURLOverride: baseURLOverride)
        }
        translator.warm()
        CalculatorRowView.loadVoices()
    }

    /// Translates the card root search shows. No card, as under a Calculator answer or on a pushed screen, stops a
    /// pending AI translation.
    func startTranslation(for sections: [ResultSection]) {
        let row = sections.first { $0.kind == .translate }?.rows.first
        let card: TranslationCard? = if case .translation(let card) = row?.kind { card } else { nil }
        translator.want(navigation.top == nil ? card?.query : nil)
    }

    /// Read on each AI translation, so a model picked in Settings > AI applies to the next one.
    private func translationProvider(
        keychain: KeychainStore, baseURLOverride: URL?
    ) -> Result<any ChatProvider, AIProviderConfig.SetupError> {
        let providers = AIModelChoice.translationProviders(settings.value(.aiProviders))
        guard let choice = AIModelChoice.current(saved: settings.value(.translateModel), in: providers),
              let config = providers.first(where: { $0.id == choice.providerID }) else {
            return .failure(.init(message: "Add an AI Provider in Settings to Translate"))
        }
        do {
            return .success(try config.provider(
                model: choice.model, apiKey: try keychain.key(for: config.id), baseURLOverride: baseURLOverride,
                claudeExecutable: URL(fileURLWithPath: "/usr/bin/false"), folder: URL(fileURLWithPath: "/")
            ))
        } catch let error as AIProviderConfig.SetupError {
            return .failure(error)
        } catch {
            log.reportError("translate.key.read failed: \(error, privacy: .public)")
            return .failure(.init(message: "Failed to Read the API Key"))
        }
    }
}
