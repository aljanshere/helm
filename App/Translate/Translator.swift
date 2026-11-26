import ErrorReports
import Foundation
import HelmCore
import os
// TranslationSession and LanguageAvailability are not Sendable; Translator calls them only from its own tasks.
@preconcurrency import Translation

/// Translates the newest Translate card's query, off the keystroke. One translation runs at a time, and once it lands
/// the newest query starts, so fast typing never queues stale ones. Apple's answer lands as soon as it is ready; an AI
/// translation first waits for a typing pause, and the next query cancels it.
@MainActor
final class Translator {
    private struct Running {
        let ticket: Int
        let task: Task<Void, Never>
        var waitsForAI = false
    }

    /// AI translations cost a request each, so they start only once typing pauses this long.
    static let typingPause = Duration.milliseconds(300)
    /// The strategy Apple's 47 offline languages need; `LanguageAvailability` must use the same one.
    @available(macOS 26.4, *)
    private static let strategy = TranslationSession.Strategy.highFidelity

    /// The outcome root search already holds for a query, so a known one is not translated again.
    var known: (TranslateQuery) -> TranslationOutcome? = { _ in nil }
    var onLand: (TranslateQuery, TranslationOutcome) -> Void = { _, _ in }
    /// The provider of the Translate model in Settings > AI, or why there is none.
    var aiProvider: () -> Result<any ChatProvider, AIProviderConfig.SetupError> = {
        .failure(.init(message: "Choose a Translate Model in Settings"))
    }

    private let log = Logger(subsystem: "com.aljan.helm", category: "translate")
    private let availability = Translator.makeAvailability()
    private var sessions: [String: TranslationSession] = [:]
    /// Pairs whose languages are on this Mac. A pair that is not stays unknown, so a later download is picked up.
    private var installedPairs: Set<String> = []
    private var latest: TranslateQuery?
    private var running: Running?
    private var tickets = 0

    /// Called on every root search refresh; a query equal to the last one changes nothing.
    func want(_ query: TranslateQuery?) {
        guard query != latest else { return }
        latest = query
        if running?.waitsForAI == true {
            running?.task.cancel()
            running = nil
        }
        startNewest()
    }

    /// Apple's first translation after launch takes seconds and later ones a fraction of one, so one translation of
    /// an installed pair runs at launch. With no language on this Mac it does nothing.
    func warm() {
        Task { [weak self] in
            guard let self else { return }
            let english = TranslationLanguage(code: "en")
            for language in await availability.supportedLanguages where language.minimalIdentifier != "en" {
                let target = TranslationLanguage(code: language.minimalIdentifier)
                guard await isInstalled(english, target) else { continue }
                let start = ProcessInfo.processInfo.systemUptime
                _ = try? await session(english, target).translate("Hello")
                let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
                log.notice("translate.warmed ms=\(elapsed, format: .fixed(precision: 0))")
                return
            }
            log.notice("translate.warm skipped: no installed language")
        }
    }

    private func startNewest() {
        guard running == nil, let query = latest else { return }
        if let known = known(query) {
            guard case .failed = known else { return }
        }
        tickets += 1
        let ticket = tickets
        let task = Task { [weak self] in
            guard let self else { return }
            let outcome = await translate(query, ticket: ticket)
            guard running?.ticket == ticket else { return }
            running = nil
            if let outcome { onLand(query, outcome) }
            // A failed query waits for the next one, so a failure is not retried in a loop.
            if latest != query { startNewest() }
        }
        running = Running(ticket: ticket, task: task)
    }

    /// Nil when the query was given up, because a newer one replaced it.
    private func translate(_ query: TranslateQuery, ticket: Int) async -> TranslationOutcome? {
        let text = query.text
        let source = await Task.detached(priority: .userInitiated) { LanguageDetector.language(of: text) }.value
        if source?.base == query.target.base { return .sameLanguage }
        let installed = if let source { await isInstalled(source, query.target) } else { false }
        if let source, TranslationEngine.pick(source: source, appleInstalled: installed) == .apple {
            return await translateWithApple(query, from: source)
        }
        guard latest == query, running?.ticket == ticket else { return nil }
        running?.waitsForAI = true
        guard (try? await Task.sleep(for: Self.typingPause)) != nil else { return nil }
        return await translateWithAI(query, from: source)
    }

    private func translateWithApple(
        _ query: TranslateQuery, from source: TranslationLanguage
    ) async -> TranslationOutcome {
        let start = ProcessInfo.processInfo.systemUptime
        do {
            let response = try await session(source, query.target).translate(query.text)
            let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
            log.notice("""
                translate.landed engine=apple ms=\(elapsed, format: .fixed(precision: 0)) \
                pair=\(source.code, privacy: .public)>\(query.target.code, privacy: .public)
                """)
            return .translated(response.targetText, source: source, engine: .apple)
        } catch {
            log.reportError("translate.apple failed: \(error, privacy: .public)")
            return .failed("Apple Translation Failed")
        }
    }

    /// A request that fails before the reply starts is retried once, with a warning in the log; a 401 is a wrong key,
    /// which a retry cannot fix.
    private func translateWithAI(
        _ query: TranslateQuery, from source: TranslationLanguage?
    ) async -> TranslationOutcome? {
        let provider: any ChatProvider
        switch aiProvider() {
        case .success(let made): provider = made
        case .failure(let error): return .failed(error.message)
        }
        let invocation = provider.invocation(
            history: [ChatTurn(role: .user, text: query.text)], sessionID: nil, instructions: query.aiInstructions
        )
        let start = ProcessInfo.processInfo.systemUptime
        for attempt in 1...2 {
            do {
                let reply = try await Self.reply(to: invocation, from: provider)
                guard !Task.isCancelled else { return nil }
                if let failure = reply.failure {
                    log.reportError("translate.ai failed cause=\(failure.cause.rawValue, privacy: .public)")
                    return .failed(failure.message)
                }
                let text = reply.text
                guard !text.isEmpty else {
                    return .failed("\(provider.name) Sent No Translation")
                }
                let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
                log.notice("""
                    translate.landed engine=ai ms=\(elapsed, format: .fixed(precision: 0)) \
                    target=\(query.target.code, privacy: .public)
                    """)
                return .translated(text, source: source, engine: .aiModel)
            } catch let failure as ProviderClient.RequestFailure {
                guard !Task.isCancelled else { return nil }
                if attempt == 1, failure.status != 401 {
                    log.warning("translate.ai retrying status=\(failure.status ?? 0)")
                    continue
                }
                log.reportError("""
                    translate.ai request failed provider=\(provider.name, privacy: .public) \
                    status=\(failure.status ?? 0) reason=\(failure.reason, privacy: .public) \
                    cause=\(failure.cause ?? failure, privacy: .public)
                    """)
                let what = failure.status.map { "Error \($0)" } ?? "Is Not Reachable"
                return .failed("\(provider.name) \(what)")
            } catch {
                return nil
            }
        }
        return nil
    }

    /// The reply's whole text, trimmed, or the failure the stream reported.
    private static func reply(
        to invocation: ChatInvocation, from provider: any ChatProvider
    ) async throws -> (text: String, failure: ReplyFailure?) {
        var text = ""
        for try await batch in ProviderClient.stream(invocation, parser: provider.makeParser()) {
            for event in batch.events {
                if case .textDelta(let delta) = event { text += delta }
                if case .failed(let failure) = event { return (text, failure) }
            }
        }
        return (text.trimmingCharacters(in: .whitespacesAndNewlines), nil)
    }

    private func isInstalled(_ source: TranslationLanguage, _ target: TranslationLanguage) async -> Bool {
        let pair = "\(source.code)>\(target.code)"
        if installedPairs.contains(pair) { return true }
        let status = await availability.status(
            from: Locale.Language(identifier: source.code), to: Locale.Language(identifier: target.code)
        )
        guard status == .installed else { return false }
        installedPairs.insert(pair)
        return true
    }

    /// One session per pair, kept for the app's life, because a new one starts cold.
    private func session(_ source: TranslationLanguage, _ target: TranslationLanguage) -> TranslationSession {
        let pair = "\(source.code)>\(target.code)"
        if let session = sessions[pair] { return session }
        let from = Locale.Language(identifier: source.code)
        let into = Locale.Language(identifier: target.code)
        let session = if #available(macOS 26.4, *) {
            TranslationSession(installedSource: from, target: into, preferredStrategy: Self.strategy)
        } else {
            TranslationSession(installedSource: from, target: into)
        }
        sessions[pair] = session
        return session
    }

    private static func makeAvailability() -> LanguageAvailability {
        guard #available(macOS 26.4, *) else { return LanguageAvailability() }
        return LanguageAvailability(preferredStrategy: strategy)
    }
}
