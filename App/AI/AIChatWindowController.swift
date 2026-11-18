import AppKit
import HelmCore
import os

/// The AI Chat window: the chat list, the model and folder pickers, the transcript, and the input. One reply streams
/// at a time; it keeps streaming into its chat while another chat shows, and closing the window stops it.
final class AIChatWindowController: NSWindowController, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate,
    NSTextViewDelegate {
    struct Environment {
        /// `HELM_AI_BASE_URL`, which points every HTTP provider at the verify stub.
        let baseURLOverride: URL?
        /// `HELM_CLAUDE_BIN`, else the first `claude` found in the usual install folders.
        let claudeExecutable: URL?

        init(_ variables: [String: String]) {
            baseURLOverride = variables["HELM_AI_BASE_URL"].flatMap(URL.init(string:))
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            let candidates = [variables["HELM_CLAUDE_BIN"]].compactMap { $0 }
                + ["\(home)/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
            claudeExecutable = candidates.first(where: FileManager.default.isExecutableFile(atPath:))
                .map(URL.init(fileURLWithPath:))
        }
    }

    struct ActiveReply {
        let chat: ChatID
        let provider: String
        /// The chat's folder when the reply started, where a Claude Code session lives.
        let folder: String
        var reply = ChatReply()
        var task: Task<Void, Never>?
        var drawnText = false
        var drawQueued = false
        var nextDraw = DispatchTime.now()
    }

    static let listWidth: CGFloat = 232
    static let retryDelay = Duration.seconds(1)

    let repository: ChatRepository
    let settings: SettingsStore
    let keychain: KeychainStore
    let environment: Environment
    private let onClose: () -> Void
    let log = Logger(subsystem: "com.aljan.helm", category: "ai")
    let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")

    let chatList = NSTableView()
    let transcript = ChatTranscriptView()
    let input = NSTextView()
    let modelPicker = NSPopUpButton()
    let folderButton = NSButton()
    let toast = ToastPill()

    private(set) var selected: ChatID?
    private(set) var messages: [ChatMessage] = []
    var active: ActiveReply?
    private var choices: [AIModelChoice] = []

    init(
        repository: ChatRepository, settings: SettingsStore, keychain: KeychainStore, environment: Environment,
        onClose: @escaping () -> Void
    ) {
        self.repository = repository
        self.settings = settings
        self.keychain = keychain
        self.environment = environment
        self.onClose = onClose
        // [U] the target app's AI Chat window size, not measured live.
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 860, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
        )
        window.title = "AI Chat"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 600, height: 400)
        super.init(window: window)
        window.delegate = self
        window.contentView = makeContent()
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        log.notice("ai_chat.freed")
    }

    /// `keyDown` is the uptime of the key that opened the window, for `ai_window_ms`.
    func show(sending query: String?, keyDown: TimeInterval?) {
        reloadModels()
        if let query {
            newChat(nil)
            send(query)
        } else if selected == nil {
            select(repository.chats.first?.id)
        }
        guard let window else { return }
        showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(input)
        window.displayIfNeeded()
        if let keyDown {
            let elapsed = (ProcessInfo.processInfo.systemUptime - keyDown) * 1000
            perfLog.notice("ai_window_ms=\(elapsed, format: .fixed(precision: 2))")
        }
        // The launcher hands focus back to the previous app as it hides, so activation waits a turn, as Settings does.
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
        log.notice("ai_chat.shown chats=\(self.repository.chats.count)")
    }

    /// The shown chat is reused while it is still empty, so ⌘N and Quick AI never pile up empty chats.
    @objc func newChat(_ sender: Any?) {
        if let selected, messages.isEmpty, active?.chat != selected { return }
        do {
            select(try repository.createChat(folder: "~").id)
        } catch {
            log.error("ai.chat.create failed: \(error, privacy: .public)")
            showToast("Failed to Create Chat", style: .failure)
        }
        window?.makeFirstResponder(input)
    }

    func select(_ chat: ChatID?) {
        selected = chat
        reloadMessages()
        chatList.reloadData()
        if let chat, let row = repository.chats.firstIndex(where: { $0.id == chat }) {
            chatList.selectRowIndexes([row], byExtendingSelection: false)
        }
        updateFolderButton()
    }

    func reloadMessages() {
        guard let selected else {
            messages = []
            transcript.show([], draft: "")
            return
        }
        do {
            messages = try repository.messages(in: selected)
        } catch {
            log.error("ai.messages.read failed: \(error, privacy: .public)")
            messages = []
        }
        transcript.show(messages, draft: active?.chat == selected ? active?.reply.draft ?? "" : "")
    }

    var providers: [AIProviderConfig] { settings.value(.aiProviders) }

    var currentChoice: AIModelChoice? {
        AIModelChoice.current(saved: settings.value(.aiDefaultModel), in: providers)
    }

    func reloadModels() {
        let providers = providers
        choices = AIModelChoice.all(providers)
        modelPicker.removeAllItems()
        for choice in choices {
            let provider = providers.first { $0.id == choice.providerID }
            let isDefault = provider?.kind == .claudeCode && choice.model == AIProviderConfig.claudeCodeDefaultModel
            let name = provider?.name ?? choice.providerID
            modelPicker.addItem(withTitle: isDefault ? name : "\(name) · \(choice.model)")
        }
        if let current = currentChoice, let index = choices.firstIndex(of: current) {
            modelPicker.selectItem(at: index)
        }
        updateFolderButton()
    }

    @objc func modelPicked() {
        guard choices.indices.contains(modelPicker.indexOfSelectedItem) else { return }
        let choice = choices[modelPicker.indexOfSelectedItem]
        do {
            try settings.set(choice, for: .aiDefaultModel)
        } catch {
            log.error("ai.model.save failed: \(error, privacy: .public)")
        }
        updateFolderButton()
    }

    private func updateFolderButton() {
        let isClaudeCode = providers.first { $0.id == currentChoice?.providerID }?.kind == .claudeCode
        folderButton.isHidden = !isClaudeCode
        let folder = selected.flatMap { repository[$0]?.folder } ?? "~"
        folderButton.title = folder == "~" ? "~" : (folder as NSString).lastPathComponent
        folderButton.toolTip = folder
    }

    @objc func pickFolder() {
        guard let window else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Use Folder"
        panel.beginSheetModal(for: window) { [weak self] response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url else { return }
                self?.setFolder(url.path)
            }
        }
    }

    private func setFolder(_ path: String) {
        do {
            let chat = try selected ?? repository.createChat(folder: path).id
            try repository.setFolder(path, for: chat)
            select(chat)
        } catch {
            log.error("ai.folder.save failed: \(error, privacy: .public)")
            showToast("Failed to Save Folder", style: .failure)
        }
    }

    func showToast(_ text: String, style: ToastPill.Style) {
        toast.show(text, style: style)
        log.notice("ai.toast style=\(String(describing: style), privacy: .public) text=\(text, privacy: .public)")
    }

    func windowWillClose(_ notification: Notification) {
        stopReply()
        toast.dismiss()
        window?.contentView = nil
        onClose()
        log.notice("ai_chat.closed")
    }
}
