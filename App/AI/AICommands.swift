import AppKit
import HelmCore

enum AICommands {
    static let chat = CommandID("helm.ai-chat")
    static let askAI = CommandID("helm.ask-ai")

    static let table = [
        Command(
            id: chat, title: "AI Chat", subtitle: "AI",
            icon: .tile(symbol: "bubble.left.and.text.bubble.right.fill", group: .aiChat)
        ),
        Command(
            id: askAI, title: "Ask AI", subtitle: "AI", icon: .tile(symbol: "sparkles", group: .aiChat),
            fallback: .takesQuery
        )
    ]
}

extension PanelController {
    /// Returns false when `command` is not an AI command. Ask AI sends the query only from its fallback row, the
    /// one caller that passes `query`.
    func openAICommand(_ command: CommandID, query: String?) -> Bool {
        switch command {
        case AICommands.chat:
            openAIChat(sending: nil)
        case AICommands.askAI:
            openQuickAI(sending: query == nil ? nil : quickAIQuery)
        default:
            return false
        }
        return true
    }

    /// Tab in root search opens Quick AI in the launcher, sending the query when there is one.
    func quickAI() -> Bool {
        guard navigation.top == nil else { return false }
        if refusedOnDesktop("open", on: .command(QuickAIScreen.command)) { return true }
        openQuickAI(sending: quickAIQuery)
        return true
    }

    /// The query becomes the first message, so root search starts empty when the screen pops.
    private func openQuickAI(sending query: String?) {
        guard let chat = aiChat() else { return }
        let screen = QuickAIScreen(chat: chat)
        screen.onBack = { [unowned self] in popScreen() }
        screen.onOpenInWindow = { [unowned self] in openQuickAIInWindow() }
        screen.pane.onActions = { [unowned self] in _ = handle(.toggleActionPanel) }
        screen.pane.onPlus = { chat.run(.newChat, on: chat.selected) }
        screen.pane.input.onKeys = { [unowned self] keys in runOnQuickAI(keys) }
        log.notice("ai_chat.open quick=\(query != nil) in=launcher")
        chat.showQuickAI(in: screen.pane, sending: query)
        header.field.stringValue = ""
        push(screen, command: QuickAIScreen.command)
    }

    /// The chat, and a reply that still streams, move to the AI Chat window; the launcher closes back to root search.
    func openQuickAIInWindow() {
        guard let screen = navigation.top?.content as? QuickAIScreen else { return }
        send(.commandRan(closesWindow: true, at: Date()))
        popToRoot()
        screen.chat.run(.openInWindow, on: screen.chat.selected)
    }

    var quickAIScreen: QuickAIScreen? { navigation.top?.content as? QuickAIScreen }

    var quickAIActionSections: [ActionSection]? { quickAIScreen?.chat.quickAIActionSections }

    /// On Quick AI, Esc goes back and ⌘K, ⌘Esc, ⌘W, and ⌘Q do what they do everywhere; every other panel key, such
    /// as ↑, ↓, ↵, or Tab, is the input's. Nil off Quick AI.
    func handleOnQuickAI(_ shortcut: Shortcut) -> Bool? {
        guard quickAIScreen != nil else { return nil }
        switch shortcut {
        case .escape:
            escape(searchHasText: false)
            return true
        case .toggleActionPanel, .popToRoot, .closeWindow: return nil
        default: return false
        }
    }

    func runOnScreen(_ action: Action) -> Bool {
        runOnGrid(action) || runOnQuickAI(action)
    }

    /// Runs a ⌘K row of Quick AI; false off Quick AI. A model row picks that model.
    func runOnQuickAI(_ action: Action) -> Bool {
        guard let chat = quickAIScreen?.chat else { return false }
        closeActionPanel()
        guard action.id != AIChatAction.openInWindow.rawValue else {
            openQuickAIInWindow()
            return true
        }
        return chat.runQuickAI(action.id)
    }

    /// A Quick AI shortcut, typed in its input or while ⌘K shows. ⇧⌘M opens ⌘K on the models.
    func runOnQuickAI(_ keys: KeyCombo) -> Bool {
        guard let chat = quickAIScreen?.chat,
              let action = chat.quickAIActionSections.flatMap(\.actions).first(where: { $0.shortcut == keys })
        else { return false }
        guard case .submenu(let models) = action.kind else { return runOnQuickAI(action) }
        closeActionPanel()
        openActionPanel(models)
        return true
    }

    var quickAIQuery: String? {
        let query = rootSearchTerm.trimmingCharacters(in: .whitespaces)
        return navigation.top == nil && !query.isEmpty ? query : nil
    }

    private func openAIChat(sending query: String?) {
        let keyDown = NSApp.currentEvent.flatMap { $0.type == .keyDown ? $0.timestamp : nil }
        log.notice("ai_chat.open quick=\(query != nil)")
        send(.commandRan(closesWindow: true, at: Date()))
        NSApp.sendAction(
            #selector(AppDelegate.openAIChat(_:)), to: nil, from: AIChatRequest(query: query, keyDown: keyDown)
        )
    }
}

/// What the launcher asks AppDelegate's `openAIChat(_:)` for: the query to send, and the uptime of the key that
/// opened the window.
final class AIChatRequest: NSObject {
    let query: String?
    let keyDown: TimeInterval?
    /// The chat Quick AI moves to the window.
    let chat: ChatID?

    init(query: String?, keyDown: TimeInterval?, chat: ChatID? = nil) {
        self.query = query
        self.keyDown = keyDown
        self.chat = chat
    }
}
