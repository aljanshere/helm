import Foundation

/// One streamed reply. Text gathers in `draft` and thinking in `thinking` until the next part of the reply, the finish,
/// or a failure saves it, so a reply split by thinking and tool calls is stored in the order it was shown. A reply
/// shows its thinking or its draft, never both: thinking starts only after the draft was saved, and ends when the
/// next text or tool call arrives.
public struct ChatReply: Sendable {
    public enum Step: Equatable, Sendable {
        case session(String)
        case save(ChatMessageRole, String)
        case finished
        case failed(ReplyFailure)
    }

    public private(set) var draft = ""
    /// The open thinking block, or nil when none is open.
    public private(set) var thinking: String?
    /// True once any event arrived, after which a failed request is not retried.
    public private(set) var hasStarted = false
    public private(set) var isDone = false
    /// True once thinking, text, or a tool call arrived.
    private var hasContent = false
    /// The uptime the open thinking block started at.
    private var thinkingSince: TimeInterval = 0

    public init() {}

    /// What the transcript shows as the live thinking row: the open block, or an empty row until the reply has
    /// content, so the user sees at once that the reply started.
    public var shownThinking: String? {
        thinking ?? (hasContent || isDone ? nil : "")
    }

    /// `now` is the uptime the event arrived at, which times the thinking.
    public mutating func apply(_ event: ChatEvent, at now: TimeInterval) -> [Step] {
        guard !isDone else { return [] }
        hasStarted = true
        switch event {
        case .session(let id):
            return [.session(id)]
        case .thinkingDelta(let text):
            hasContent = true
            guard let open = thinking else {
                thinking = text
                thinkingSince = now
                return flushDraft()
            }
            thinking = open + text
            return []
        case .textDelta(let text):
            hasContent = true
            let steps = flushThinking(at: now)
            draft += text
            return steps
        case .toolUse(let name, let input):
            hasContent = true
            return flush(at: now) + [.save(.tool, "\(name)\n\(input)")]
        case .finished:
            isDone = true
            return flush(at: now) + [.finished]
        case .failed(let failure):
            isDone = true
            return flush(at: now) + [.failed(failure)]
        }
    }

    private mutating func flush(at now: TimeInterval) -> [Step] {
        flushThinking(at: now) + flushDraft()
    }

    /// A thinking row's text is its whole seconds, a newline, and the thinking.
    private mutating func flushThinking(at now: TimeInterval) -> [Step] {
        guard let text = thinking else { return [] }
        thinking = nil
        let seconds = Int((now - thinkingSince).rounded())
        return [.save(.thinking, "\(max(1, seconds))\n\(text)")]
    }

    private mutating func flushDraft() -> [Step] {
        guard !draft.isEmpty else { return [] }
        defer { draft = "" }
        return [.save(.assistant, draft)]
    }
}
