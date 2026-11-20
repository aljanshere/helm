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
            openAIChat(sending: query == nil ? nil : quickAIQuery)
        default:
            return false
        }
        return true
    }

    /// Tab in root search opens AI Chat, sending the query when there is one.
    func quickAI() -> Bool {
        guard navigation.top == nil else { return false }
        openAIChat(sending: quickAIQuery)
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

    init(query: String?, keyDown: TimeInterval?) {
        self.query = query
        self.keyDown = keyDown
    }
}
