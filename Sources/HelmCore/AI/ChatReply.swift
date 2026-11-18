/// One streamed reply. Text gathers in `draft` until a tool row, the finish, or a failure saves it, so a reply split by
/// tool calls is stored in the order it was shown.
public struct ChatReply: Sendable {
    public enum Step: Equatable, Sendable {
        case session(String)
        case save(ChatMessageRole, String)
        case finished
        case failed(String)
    }

    public private(set) var draft = ""
    /// True once any event arrived, after which a failed request is not retried.
    public private(set) var hasStarted = false
    public private(set) var isDone = false

    public init() {}

    public mutating func apply(_ event: ChatEvent) -> [Step] {
        guard !isDone else { return [] }
        hasStarted = true
        switch event {
        case .session(let id):
            return [.session(id)]
        case .textDelta(let text):
            draft += text
            return []
        case .toolUse(let name, let input):
            return flush() + [.save(.tool, "\(name)\n\(input)")]
        case .finished:
            isDone = true
            return flush() + [.finished]
        case .failed(let message):
            isDone = true
            return flush() + [.failed(message)]
        }
    }

    private mutating func flush() -> [Step] {
        guard !draft.isEmpty else { return [] }
        defer { draft = "" }
        return [.save(.assistant, draft)]
    }
}
