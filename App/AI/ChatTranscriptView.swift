import AppKit
import HelmCore

/// The messages of one chat in one read-only text view. The reply that is streaming is drawn after the saved
/// messages, and each delta redraws only that tail. A tool row shows collapsed and opens on click.
final class ChatTranscriptView: NSScrollView, NSTextViewDelegate {
    private static let toolScheme = "helm-tool"

    private let textView = NSTextView()
    private var messages: [ChatMessage] = []
    private var draft = ""
    private var expandedTools: Set<String> = []
    /// Where the streaming reply starts in the text storage.
    private var savedLength = 0

    init() {
        super.init(frame: .zero)
        hasVerticalScroller = true
        drawsBackground = false
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 20, height: 16)
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.linkTextAttributes = [.foregroundColor: Tokens.textSecondary, .cursor: NSCursor.pointingHand]
        textView.delegate = self
        textView.setAccessibilityIdentifier("helm.ai.transcript")
        documentView = textView
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var text: String { textView.string }

    func show(_ messages: [ChatMessage], draft: String) {
        self.messages = messages
        self.draft = draft
        let storage = NSMutableAttributedString()
        for message in messages { storage.append(render(message)) }
        savedLength = storage.length
        storage.append(renderReply(draft))
        textView.textStorage?.setAttributedString(storage)
        scrollToBottom()
    }

    func showDraft(_ draft: String) {
        guard let storage = textView.textStorage else { return }
        self.draft = draft
        storage.replaceCharacters(in: NSRange(location: savedLength, length: storage.length - savedLength),
                                  with: renderReply(draft))
        scrollToBottom()
    }

    private func scrollToBottom() {
        textView.scrollToEndOfDocument(nil)
    }

    private func renderReply(_ draft: String) -> NSAttributedString {
        draft.isEmpty ? NSAttributedString() : render(role: .assistant, body: Self.markdown(draft))
    }

    private func render(_ message: ChatMessage) -> NSAttributedString {
        switch message.role {
        case .user: render(role: .user, body: NSAttributedString(string: message.text, attributes: Self.body))
        case .assistant: render(role: .assistant, body: Self.markdown(message.text))
        case .tool: renderTool(message)
        }
    }

    private func render(role: ChatMessageRole, body: NSAttributedString) -> NSAttributedString {
        let block = NSMutableAttributedString(string: role == .user ? "You\n" : "AI\n", attributes: Self.label)
        block.append(body)
        block.append(NSAttributedString(string: "\n\n", attributes: Self.body))
        return block
    }

    private func renderTool(_ message: ChatMessage) -> NSAttributedString {
        let parts = message.text.split(separator: "\n", maxSplits: 1).map(String.init)
        let name = parts.first ?? "Tool"
        let isOpen = expandedTools.contains(message.id)
        var attributes = Self.label
        attributes[.link] = URL(string: "\(Self.toolScheme):\(message.id)")
        let row = NSMutableAttributedString(string: "\(isOpen ? "▾" : "▸") \(name)\n", attributes: attributes)
        if isOpen, parts.count > 1 {
            row.append(NSAttributedString(string: parts[1] + "\n", attributes: Self.code))
        }
        row.append(NSAttributedString(string: "\n", attributes: Self.body))
        return row
    }

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        guard let url = link as? URL, url.scheme == Self.toolScheme else { return false }
        let id = String(url.absoluteString.dropFirst(Self.toolScheme.count + 1))
        if expandedTools.remove(id) == nil { expandedTools.insert(id) }
        show(messages, draft: draft)
        return true
    }

    private static let body: [NSAttributedString.Key: Any] = [
        .font: Tokens.inter(size: 14, weight: 400), .foregroundColor: Tokens.textPrimary
    ]
    private static let label: [NSAttributedString.Key: Any] = [
        .font: Tokens.inter(size: 12, weight: 600), .foregroundColor: Tokens.textSecondary
    ]
    private static let code: [NSAttributedString.Key: Any] = [
        .font: Tokens.mono(size: 12.5), .foregroundColor: Tokens.textPrimary, .backgroundColor: Tokens.surface
    ]

    /// Prose goes through `AttributedString(markdown:)` with its inline styles; fenced code keeps JetBrains Mono.
    static func markdown(_ text: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (index, block) in ChatMarkdown.blocks(text).enumerated() {
            if index > 0 { result.append(NSAttributedString(string: "\n", attributes: body)) }
            switch block {
            case .code(let code): result.append(NSAttributedString(string: code, attributes: Self.code))
            case .prose(let prose): result.append(inline(prose))
            }
        }
        return result
    }

    private static func inline(_ prose: String) -> NSAttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard let parsed = try? AttributedString(markdown: prose, options: options) else {
            return NSAttributedString(string: prose, attributes: body)
        }
        let result = NSMutableAttributedString()
        for run in parsed.runs {
            var attributes = body
            let intent = run.inlinePresentationIntent ?? []
            if intent.contains(.code) {
                attributes = code
            } else if intent.contains(.stronglyEmphasized) {
                attributes[.font] = Tokens.inter(size: 14, weight: 650)
            } else if intent.contains(.emphasized) {
                attributes[.font] = NSFontManager.shared.convert(
                    Tokens.inter(size: 14, weight: 400), toHaveTrait: .italicFontMask
                )
            }
            // A reply could link file: or app URL schemes, which a click would open.
            if let link = run.link, ["http", "https", "mailto"].contains(link.scheme?.lowercased()) {
                attributes[.link] = link
            }
            result.append(NSAttributedString(string: String(parsed[run.range].characters), attributes: attributes))
        }
        return result
    }
}
