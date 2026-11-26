import AppKit
import ErrorReports
import HelmCore

extension AIChatWindowController: NSTextViewDelegate {
    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        let isNewline = selector == #selector(NSResponder.insertNewline(_:))
        let isLineBreak = selector == #selector(NSResponder.insertLineBreak(_:))
        // In the launcher, Tab has no field to move to, so it types nothing.
        guard isNewline || isLineBreak else {
            guard textView.window === window else { return selector == #selector(NSResponder.insertTab(_:)) }
            return window?.moveFocus(for: selector) ?? false
        }
        if isLineBreak || NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
            textView.insertText("\n", replacementRange: textView.selectedRange())
        } else {
            send(textView.string)
        }
        return true
    }

    func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        guard active == nil else {
            chatPane.setInput(raw)
            NSSound.beep()
            return
        }
        let chat: ChatID
        do {
            chat = try selected ?? repository.createChat(folder: "~").id
            try repository.append(.user, text, to: chat)
        } catch {
            log.reportError("ai.message.save failed: \(error, privacy: .public)")
            showToast("Failed to Save Message", style: .failure)
            return
        }
        chatPane.setInput("")
        select(chat)
        log.notice("ai.sent chat=\(chat.raw, privacy: .public) lines=\(text.split(separator: "\n").count)")
        startReply(in: chat)
    }

    private func startReply(in chatID: ChatID) {
        guard let chat = repository[chatID], let choice = currentChoice,
              let config = providers.first(where: { $0.id == choice.providerID }) else {
            showToast("Add an AI Provider in Settings", style: .failure)
            return
        }
        if config.kind == .claudeCode, environment.claudeExecutable == nil {
            showToast("Claude Code Is Not Installed", style: .failure)
            return
        }
        let history = ChatMessage.turns(messages)
        active = ActiveReply(chat: chatID, provider: config.name, kind: config.kind, folder: chat.folder)
        if selected == chatID { transcript.showDraft("", thinking: ChatReply().shownThinking) }
        let task = Task { [weak self] in
            guard let self, let provider = await makeProvider(config, model: choice.model, folder: chat.folder) else {
                return
            }
            active?.provider = provider.name
            let invocation = provider.invocation(
                history: history, sessionID: chat.sessionID, instructions: chat.instructions
            )
            log.notice("ai.reply.started provider=\(provider.name, privacy: .public) resumes=\(chat.sessionID != nil)")
            await stream(invocation, from: provider)
        }
        active?.task = task
    }

    /// The key is read off the main thread, because a keychain prompt blocks the read until it is answered. Nil after
    /// a failure toast, or once the reply was stopped during the read.
    private func makeProvider(
        _ config: AIProviderConfig, model: String, folder: String
    ) async -> (any ChatProvider)? {
        let apiKey: String?
        do {
            apiKey = config.kind == .claudeCode ? nil : try await keychain.key(for: config.id)
        } catch {
            guard !Task.isCancelled else { return nil }
            log.reportError("ai.key.read failed: \(error, privacy: .public)")
            failPending("Failed to Read the API Key")
            return nil
        }
        guard !Task.isCancelled else { return nil }
        do {
            return try config.provider(
                model: model, apiKey: apiKey, baseURLOverride: environment.baseURLOverride,
                claudeExecutable: environment.claudeExecutable ?? URL(fileURLWithPath: "/usr/bin/false"),
                folder: URL(fileURLWithPath: (folder as NSString).expandingTildeInPath)
            )
        } catch {
            failPending("\(error.message)")
            return nil
        }
    }

    private func failPending(_ message: ReportMessage) {
        showToast(message, style: .failure)
        active = nil
        reloadMessages()
    }

    /// A request that fails before the reply starts is retried once with a warning toast. A 401 is a wrong key, which
    /// a retry cannot fix, so it fails at once.
    private func stream(_ invocation: ChatInvocation, from provider: any ChatProvider) async {
        for attempt in 1...2 {
            do {
                for try await batch in ProviderClient.stream(invocation, parser: provider.makeParser()) {
                    apply(batch)
                    guard active != nil else { return }
                }
                if active != nil {
                    apply(.init(events: [.failed(ReplyFailure(.endedEarly, "The reply ended early."))], arrived: 0))
                }
                return
            } catch let failure as ProviderClient.RequestFailure {
                guard active != nil else { return }
                let what = failure.status.map { "Error \($0)" } ?? "Is Not Reachable"
                log.reportError("""
                    ai.request.failed provider=\(provider.name, privacy: .public) \
                    status=\(failure.status ?? 0) attempt=\(attempt) reason=\(failure.reason, privacy: .public) \
                    cause=\(failure.cause ?? failure, privacy: .public)
                    """)
                if attempt == 1, failure.status != 401, active?.reply.hasStarted == false {
                    showToast("\(provider.name) \(what), Retrying", style: .warning)
                    // The pause keeps the warning readable and gives a busy server a moment.
                    guard (try? await Task.sleep(for: Self.retryDelay)) != nil, active != nil else { return }
                    continue
                }
                if let status = failure.status {
                    showToast("\(provider.name) Error \(status)", style: .failure)
                } else {
                    showToast("\(provider.name) Is Not Reachable", style: .failure)
                }
                active = nil
                reloadMessages()
                return
            } catch {
                return
            }
        }
    }

    private func apply(_ batch: ProviderClient.Batch) {
        guard var current = active else { return }
        var saved = false
        let now = ProcessInfo.processInfo.systemUptime
        for step in batch.events.flatMap({ current.reply.apply($0, at: now) }) where perform(step, in: current) {
            saved = true
        }
        active = current.reply.isDone ? nil : current
        guard selected == current.chat else { return }
        // A reply that ends without saving anything still redraws, so its empty thinking row goes away.
        if saved || current.reply.isDone {
            select(current.chat)
            drew(current, arrived: batch.arrived, hasText: saved)
        } else if !current.drawQueued {
            active?.drawQueued = true
            DispatchQueue.main.asyncAfter(deadline: current.nextDraw) { [weak self] in
                MainActor.assumeIsolated { self?.drawDraft(arrived: batch.arrived) }
            }
        }
    }

    /// The next draw waits as long as this one took, and the deltas that arrive meanwhile join it, so a slow draw
    /// (a long paragraph is laid out whole) lowers the frame rate instead of falling behind the stream.
    private func drawDraft(arrived: TimeInterval) {
        guard let current = active, current.drawQueued else { return }
        let start = DispatchTime.now()
        active?.drawQueued = false
        guard selected == current.chat else { return }
        transcript.showDraft(current.reply.draft, thinking: current.reply.shownThinking)
        chatPane.showsEmptyState = false
        drew(current, arrived: arrived, hasText: !current.reply.draft.isEmpty)
        let end = DispatchTime.now()
        active?.nextDraw = end + .nanoseconds(Int(end.uptimeNanoseconds - start.uptimeNanoseconds))
    }

    private func drew(_ current: ActiveReply, arrived: TimeInterval, hasText: Bool) {
        transcript.displayIfNeeded()
        log.notice("ai.text_drawn length=\(self.transcript.text.utf16.count)")
        guard !current.drawnText, hasText, arrived > 0 else { return }
        active?.drawnText = true
        let elapsed = (ProcessInfo.processInfo.systemUptime - arrived) * 1000
        perfLog.notice("ai_first_token_ms=\(elapsed, format: .fixed(precision: 2))")
    }

    /// Returns true when the step saved a message.
    private func perform(_ step: ChatReply.Step, in current: ActiveReply) -> Bool {
        switch step {
        case .session(let id):
            do {
                try repository.setSession(id, for: current.chat, startedIn: current.folder)
            } catch {
                log.reportError("ai.session.save failed: \(error, privacy: .public)")
            }
        case .save(let role, let text):
            do {
                try repository.append(role, text, to: current.chat)
                return true
            } catch {
                log.reportError("ai.message.save failed: \(error, privacy: .public)")
                showToast("Failed to Save Reply", style: .failure)
            }
        case .finished:
            log.notice("ai.reply.finished chat=\(current.chat.raw, privacy: .public)")
        case .failed(let failure):
            log.reportError("""
                ai.reply.failed provider=\(current.provider, privacy: .public) cause=\(code: failure.cause) \
                number=\(failure.number ?? 0) code=\(failure.code ?? "", privacy: .public) \
                \(failure.message, privacy: .public)
                """, tags: [ErrorReport.Tag("provider", current.kind)]
                    + (failure.reportedCode.map { [ErrorReport.Tag("failure_code", $0)] } ?? []))
            showToast("\(current.provider): \(failure.message)", style: .failure)
        }
        return false
    }

    /// Closing the window stops the reply and keeps the text that arrived.
    func stopReply() {
        guard var current = active else { return }
        active = nil
        current.task?.cancel()
        let now = ProcessInfo.processInfo.systemUptime
        for case let .save(role, text) in current.reply.apply(.failed(ReplyFailure(.stopped, "Stopped")), at: now) {
            do {
                try repository.append(role, text, to: current.chat)
            } catch {
                log.reportError("ai.message.save failed: \(error, privacy: .public)")
            }
        }
        if selected == current.chat { reloadMessages() }
        log.notice("ai.reply.stopped chat=\(current.chat.raw, privacy: .public)")
    }
}
