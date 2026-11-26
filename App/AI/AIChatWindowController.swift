import AppKit
import ErrorReports
import HelmCore
import os

/// The AI Chat window: a sidebar of chats, the chat with its input bar, and the Chat Settings inspector. Every picker
/// and the actions list open inside it. One reply streams at a time; it keeps streaming into its chat while another
/// chat shows, and closing the window stops it.
final class AIChatWindowController: NSWindowController, NSWindowDelegate {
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
        var provider: String
        let kind: AIProviderConfig.Kind
        /// The chat's folder when the reply started, where a Claude Code session lives.
        let folder: String
        var reply = ChatReply()
        var task: Task<Void, Never>?
        var drawnText = false
        var drawQueued = false
        var nextDraw = DispatchTime.now()
    }

    static let retryDelay = Duration.seconds(1)
    /// The chat keeps this width beside the side panes: a pane that opens hides the other one rather than widen the
    /// window. The narrowest window still fits the chat beside Chat Settings.
    static let chatMinWidth: CGFloat = 340
    static let chatSettingsWidth: CGFloat = 300
    /// The sidebar's width as the window opens, as the target's 280.
    static let sidebarWidth: CGFloat = 280
    /// The frame the window last closed with: a reopened window keeps it until Helm quits.
    private static var closedFrame: NSRect?

    let repository: ChatRepository
    let settings: SettingsStore
    let keychain: KeychainStore
    let environment: Environment
    private let onClose: () -> Void
    let log = Logger(subsystem: "com.aljan.helm", category: "ai")
    let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")

    let sidebar = ChatSidebarController()
    let windowPane = ChatPaneController()
    /// Where the shown chat draws: the window's pane, or Quick AI's while the launcher shows it. The surface that shows
    /// last takes it, and a streaming reply follows it there.
    private(set) var chatPane: ChatPaneController
    let chatSettings = ChatSettingsPane()
    let split = ChatSplitViewController()
    let actionPanel = ActionPanelWindow()
    let actionList = ActionPanelViewController(style: .aiChat)
    var actionPanelClickMonitor: Any?
    let modelPicker = ModelPickerController()
    let confirmAlert = ConfirmAlert()
    var transcript: ChatTranscriptView { chatPane.transcript }
    var input: NSTextView { chatPane.input }

    private(set) var selected: ChatID?
    private(set) var messages: [ChatMessage] = []
    var active: ActiveReply?
    var layoutObservers: [NSKeyValueObservation] = []
    /// The side panes' target while a transition runs, nil between transitions.
    var paneTarget: AIChatLayout?
    var onPanesShown: (() -> Void)?
    var titlesLeading = NSLayoutConstraint()

    init(
        repository: ChatRepository, settings: SettingsStore, keychain: KeychainStore, environment: Environment,
        onClose: @escaping () -> Void
    ) {
        self.repository = repository
        self.settings = settings
        self.keychain = keychain
        self.environment = environment
        self.onClose = onClose
        chatPane = windowPane
        // [U] The AI Chat window size is not measured live.
        let window = AIChatWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            // Deferred, so the window server builds the window once, as it shows, not again on each resize before.
            backing: .buffered, defer: true
        )
        window.title = ChatThread.untitled
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 640, height: 420)
        window.showGlass()
        super.init(window: window)
        window.delegate = self
        actionPanel.delegate = self
        window.onKeys = { [unowned self] keys in runShortcut(keys) }
        makeContent()
        if let frame = Self.closedFrame {
            window.setFrame(frame, display: false)
            return
        }
        // A content view controller sizes the window to its fitting width: each open pane's width, at least its
        // minimum. Summing them skips the full layout solve that `fittingSize` runs as the window opens.
        let fitting = split.splitViewItems.filter { !$0.isCollapsed }
            .map { max($0.minimumThickness, $0.viewController.view.frame.width) }.reduce(0, +)
        window.setContentSize(NSSize(width: max(750, fitting), height: 600))
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        log.notice("ai_chat.freed")
    }

    /// `keyDown` is the uptime of the key that opened the window, for `ai_window_ms`. `chat` is the chat Quick AI
    /// moves here.
    func show(sending query: String?, chat: ChatID? = nil, keyDown: TimeInterval?) {
        attach(windowPane)
        reloadModels()
        if let query {
            newChat(nil)
            send(query)
        } else if let chat, repository[chat] != nil {
            select(chat)
        } else if selected == nil, let recent = repository.chats.first(where: { !$0.isArchived }) {
            select(recent.id)
        } else if selected == nil {
            newChat(nil)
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

    /// Quick AI in the launcher: a query starts a new chat with it, and no query keeps the shown chat, or starts one.
    func showQuickAI(in pane: ChatPaneController, sending query: String?) {
        attach(pane)
        reloadModels()
        if let query {
            newChat(nil)
            send(query)
        } else if selected.flatMap({ repository[$0] }).map({ $0.isArchived }) ?? true {
            newChat(nil)
        }
        log.notice("ai.quick_ai.shown query=\(query != nil)")
    }

    /// Hands the shown chat, and a reply streaming into it, to `pane`.
    func attach(_ pane: ChatPaneController) {
        guard chatPane !== pane else { return }
        chatPane.toast.dismiss()
        chatPane = pane
        pane.input.delegate = self
        select(selected)
    }

    /// `pane` left the screen: the window's pane takes the chat back, so a reply keeps streaming and the window is
    /// current whenever it can be seen.
    func detach(_ pane: ChatPaneController) {
        guard chatPane === pane else { return }
        attach(windowPane)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        guard notification.object as? NSWindow === window, chatPane !== windowPane else { return }
        attach(windowPane)
    }

    /// The shown chat is reused while it is still empty and not archived, so ⌘N and Quick AI never pile up empty
    /// chats and never write into the archive. The new chat starts with an empty input bar; a failed create keeps the
    /// draft.
    @objc func newChat(_ sender: Any?) {
        defer { input.window?.makeFirstResponder(input) }
        if let selected, messages.isEmpty, active?.chat != selected, repository[selected]?.isArchived == false {
            chatPane.setInput("")
            return
        }
        do {
            select(try repository.createChat(folder: "~").id)
            chatPane.setInput("")
        } catch {
            log.reportError("ai.chat.create failed: \(error, privacy: .public)")
            showToast("Failed to Create Chat", style: .failure)
        }
    }

    func select(_ chat: ChatID?) {
        selected = chat
        reloadMessages()
        sidebar.show(repository.chats, selected: chat)
        let thread = chat.flatMap { repository[$0] }
        window?.title = thread?.title ?? ChatThread.untitled
        chatSettings.show(thread, models: modelTitle, isClaudeCode: isClaudeCode)
        chatPane.onChatShown(thread?.title ?? ChatThread.untitled, modelTitle)
    }

    func reloadMessages() {
        guard let selected else {
            messages = []
            transcript.show([], draft: "", thinking: nil)
            chatPane.showsEmptyState = true
            return
        }
        do {
            messages = try repository.messages(in: selected)
        } catch {
            log.reportError("ai.messages.read failed: \(error, privacy: .public)")
            messages = []
        }
        let reply = active?.chat == selected ? active?.reply : nil
        transcript.show(messages, draft: reply?.draft ?? "", thinking: reply?.shownThinking)
        chatPane.showsEmptyState = messages.isEmpty && reply == nil
    }

    var providers: [AIProviderConfig] { settings.value(.aiProviders) }

    var currentChoice: AIModelChoice? {
        AIModelChoice.current(saved: settings.value(.aiDefaultModel), in: providers)
    }

    var isClaudeCode: Bool {
        providers.first { $0.id == currentChoice?.providerID }?.kind == .claudeCode
    }

    var modelTitle: String {
        currentChoice.map { ModelPickerController.title(of: $0, in: providers) } ?? "No Model"
    }

    /// Settings saved new providers, or the window opened.
    func reloadModels() {
        let thread = selected.flatMap { repository[$0] }
        chatSettings.show(thread, models: modelTitle, isClaudeCode: isClaudeCode)
        chatPane.onChatShown(thread?.title ?? ChatThread.untitled, modelTitle)
    }

    func pick(_ choice: AIModelChoice) {
        do {
            try settings.set(choice, for: .aiDefaultModel)
        } catch {
            log.reportError("ai.model.save failed: \(error, privacy: .public)")
            showToast("Failed to Save Model", style: .failure)
        }
        log.notice("ai.model.picked provider=\(choice.providerID, privacy: .public)")
        reloadModels()
    }

    func showToast(_ text: ReportMessage, style: ToastPill.Style, fileID: StaticString = #fileID,
                   function: StaticString = #function, line: Int = #line) {
        chatPane.toast.show(text, style: style, fileID: fileID, function: function, line: line)
        log.notice("ai.toast style=\(String(describing: style), privacy: .public) text=\(text.shown, privacy: .public)")
    }

    /// Another app or Helm window took the keyboard: the actions list closes, or it would float over that app.
    func windowDidResignKey(_ notification: Notification) {
        guard notification.object as? NSWindow === actionPanel, actionPanel.isShown else { return }
        dismissActionPanel()
    }

    func windowWillClose(_ notification: Notification) {
        closeActionPanel()
        // The list goes with the window, not after its fade.
        actionPanel.orderOut(nil)
        confirmAlert.dismiss()
        modelPicker.close(returningKey: false)
        stopReply()
        chatPane.toast.dismiss()
        Self.closedFrame = window?.frame
        window?.contentViewController = nil
        onClose()
        log.notice("ai_chat.closed")
    }
}

/// Hands the sidebar button to the window controller, which keeps the window's frame as the sidebar shows.
final class ChatSplitViewController: NSSplitViewController {
    var onToggleSidebar: () -> Void = {}

    override func toggleSidebar(_ sender: Any?) {
        onToggleSidebar()
    }
}

/// Hands key equivalents to the window controller before the text view or the main menu reads them.
final class AIChatWindow: NSWindow {
    var onKeys: (KeyCombo) -> Bool = { _ in false }
    /// The fields Tab and ⇧Tab cycle through; a field that is hidden or not in the window, as in a pane never shown,
    /// is skipped. AppKit's own key view loop also stops at toolbar buttons and the transcript, and does not leave the
    /// input bar.
    var focusOrder: [NSView] = []
    /// Without this the glass buttons outside the toolbar dim while the model picker or ⌘K is key.
    @objc(hasKeyAppearance) var hasKeyAppearance: Bool { keepsKeyLook }

    /// The panes' Dark glass reads what draws behind it in the window, so under Dark the window draws nothing and the
    /// glass shows the desktop. Clear's surface blends behind the window, so the window keeps its background.
    func showGlass() {
        let dark = GlassSurface.glass == .dark
        isOpaque = !dark
        backgroundColor = dark ? .clear : .windowBackgroundColor
    }

    override func becomeKey() {
        super.becomeKey()
        updateCaret()
    }

    override func resignKey() {
        super.resignKey()
        updateCaret()
    }

    override func selectNextKeyView(_ sender: Any?) {
        if !moveFocus(from: focusedField, by: 1) { super.selectNextKeyView(sender) }
    }

    override func selectPreviousKeyView(_ sender: Any?) {
        if !moveFocus(from: focusedField, by: -1) { super.selectPreviousKeyView(sender) }
    }

    /// A text field being edited is first responder through its field editor.
    private var focusedField: NSView? {
        let editor = firstResponder as? NSTextView
        return editor?.isFieldEditor == true ? editor?.delegate as? NSView : firstResponder as? NSView
    }

    /// False when `current` is no field of `focusOrder`, such as a toolbar button.
    private func moveFocus(from current: NSView?, by offset: Int) -> Bool {
        let fields = focusOrder.filter { $0.window === self && !$0.isHiddenOrHasHiddenAncestor }
        guard let index = fields.firstIndex(where: { $0 === current }) else { return false }
        makeFirstResponder(fields[(index + offset + fields.count) % fields.count])
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let composing = (firstResponder as? NSTextView)?.hasMarkedText() == true
        guard !composing, onKeys(KeyCombo(event: event)) else { return super.performKeyEquivalent(with: event) }
        return true
    }
}
