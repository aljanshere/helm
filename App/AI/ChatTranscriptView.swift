import AppKit
import HelmCore

/// The messages of one chat in one read-only text view. The reply that is streaming is drawn after the saved
/// messages, and each delta redraws only its last block. While the model thinks, a grey "Thinking…" row grows in
/// its place. Tool and thinking rows show collapsed and open on click. The window labels each message "You" or "AI".
/// The launcher draws the user's message as a bubble on the right, the reply unlabeled on the left, and each run of
/// tool calls as one row that names them and counts them, which a click opens.
final class ChatTranscriptView: NSScrollView, NSTextViewDelegate, @preconcurrency NSTextLayoutManagerDelegate {
    private static let toolScheme = "helm-tool"
    private static let bubblePadding = NSSize(width: 12, height: 8)

    private let textView = NSTextView()
    private var messages: [ChatMessage] = []
    private var draft = ""
    /// The live thinking row's text, or nil when none shows.
    private var thinking: String?
    private var expandedRows: Set<String> = []
    /// Where the streaming reply starts in the text storage.
    private var savedLength = 0
    /// The streaming reply's open block: where it starts in `draft` (UTF-8) and in the text storage. Blocks before it
    /// are final, so each delta parses and draws only from there.
    private var openDraftOffset = 0
    private var openLocation = 0
    private var closedBlocks = 0
    private let style: ChatPaneController.Style

    init(style: ChatPaneController.Style) {
        self.style = style
        super.init(frame: .zero)
        hasVerticalScroller = true
        autohidesScrollers = true
        drawsBackground = false
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        if style == .launcher {
            // The text lines up with the screen header's edges.
            textView.textContainerInset = NSSize(width: Tokens.headerPadding, height: 16)
            textView.textContainer?.lineFragmentPadding = 0
            textView.textLayoutManager?.delegate = self
        } else {
            textView.textContainerInset = NSSize(width: 20, height: 16)
        }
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

    /// A bubble's indent depends on the width (see `renderBubble`), so a new width redraws the chat.
    override func setFrameSize(_ newSize: NSSize) {
        let oldWidth = frame.width
        super.setFrameSize(newSize)
        guard style == .launcher, newSize.width != oldWidth, !messages.isEmpty else { return }
        show(messages, draft: draft, thinking: thinking)
    }

    func show(_ messages: [ChatMessage], draft: String, thinking: String?) {
        self.messages = messages
        let storage = NSMutableAttributedString()
        for run in runs(of: messages) {
            storage.append(style == .launcher && run[0].role == .tool ? renderToolGroup(run) : render(run[0]))
        }
        savedLength = storage.length
        textView.textStorage?.setAttributedString(storage)
        self.draft = ""
        self.thinking = nil
        showDraft(draft, thinking: thinking)
    }

    /// `draft` extends the draft shown last, or is empty after the reply was saved. `thinking`, the live thinking
    /// row, is nil or comes with an empty draft (see `ChatReply`).
    func showDraft(_ draft: String, thinking: String?) {
        guard let storage = textView.textStorage else { return }
        if let thinking {
            showThinking(thinking, in: storage)
            return
        }
        if self.draft.isEmpty {
            self.thinking = nil
            openDraftOffset = 0
            closedBlocks = 0
            let label = NSAttributedString(
                string: draft.isEmpty || style == .launcher ? "" : "AI\n", attributes: Self.label
            )
            storage.replaceCharacters(in: NSRange(savedLength..<storage.length), with: label)
            openLocation = savedLength + label.length
        }
        self.draft = draft
        let utf8 = draft.utf8
        let split = ChatMarkdown.split(draft[utf8.index(utf8.startIndex, offsetBy: openDraftOffset)...])
        let closed = NSMutableAttributedString()
        for block in split.closed { closed.append(renderNext(block)) }
        let tail = NSMutableAttributedString(attributedString: closed)
        if let open = split.open { tail.append(renderNext(open, counts: false)) }
        if !draft.isEmpty { tail.append(NSAttributedString(string: "\n\n", attributes: Self.body)) }
        storage.replaceCharacters(in: NSRange(openLocation..<storage.length), with: tail)
        openLocation += closed.length
        openDraftOffset = utf8.distance(from: utf8.startIndex, to: split.openStart)
        textView.scrollToEndOfDocument(nil)
    }

    /// The thinking only grows, so each delta appends its new text before the row's trailing blank line.
    private func showThinking(_ thinking: String, in storage: NSTextStorage) {
        if let shown = self.thinking {
            let added = String(thinking[thinking.utf8.index(thinking.startIndex, offsetBy: shown.utf8.count)...])
            storage.insert(NSAttributedString(string: added, attributes: Self.thought), at: storage.length - 2)
        } else {
            let row = NSMutableAttributedString(string: "Thinking…\n", attributes: Self.label)
            row.append(NSAttributedString(string: thinking, attributes: Self.thought))
            row.append(NSAttributedString(string: "\n\n", attributes: Self.body))
            storage.replaceCharacters(in: NSRange(savedLength..<storage.length), with: row)
        }
        self.thinking = thinking
        draft = ""
        textView.scrollToEndOfDocument(nil)
    }

    /// A block after the first starts on a new line, as in `markdown(_:)`.
    private func renderNext(_ block: ChatMarkdown.Block, counts: Bool = true) -> NSAttributedString {
        let result = NSMutableAttributedString(string: closedBlocks > 0 ? "\n" : "", attributes: Self.body)
        result.append(Self.render(block))
        if counts { closedBlocks += 1 }
        return result
    }

    private func render(_ message: ChatMessage) -> NSAttributedString {
        switch message.role {
        case .user where style == .launcher: renderBubble(message.text)
        case .user: render(role: .user, body: NSAttributedString(string: message.text, attributes: Self.body))
        case .assistant: render(role: .assistant, body: Self.markdown(message.text))
        case .tool: renderDisclosure(message, title: { $0 }, body: Self.code)
        case .thinking: renderDisclosure(message, title: { "Thought for \($0)s" }, body: Self.thought)
        }
    }

    private func render(role: ChatMessageRole, body: NSAttributedString) -> NSAttributedString {
        let block = NSMutableAttributedString()
        if style == .window {
            block.append(NSAttributedString(string: role == .user ? "You\n" : "AI\n", attributes: Self.label))
        }
        block.append(body)
        block.append(NSAttributedString(string: "\n\n", attributes: Self.body))
        return block
    }

    /// One paragraph indented so its lines end `bubblePadding` before the trailing edge and are no wider than its
    /// widest line; `BubbleLayoutFragment` draws the bubble behind it. The bubble is at most 70% of the width. Line
    /// breaks become line separators, so a message of several lines is still one paragraph and one bubble.
    private func renderBubble(_ message: String) -> NSAttributedString {
        let padding = Self.bubblePadding
        let text = message.replacingOccurrences(of: "\n", with: "\u{2028}")
        let width = contentSize.width - 2 * textView.textContainerInset.width
        let textWidth = ceil(NSAttributedString(string: text, attributes: Self.body).boundingRect(
            with: NSSize(width: max(1, width * 0.7 - 2 * padding.width), height: .greatestFiniteMagnitude),
            options: .usesLineFragmentOrigin
        ).width)
        let paragraph = NSMutableParagraphStyle()
        paragraph.headIndent = max(0, width - textWidth - padding.width)
        paragraph.firstLineHeadIndent = paragraph.headIndent
        paragraph.tailIndent = -padding.width
        paragraph.paragraphSpacingBefore = padding.height
        paragraph.paragraphSpacing = padding.height
        var attributes = Self.body
        attributes[.paragraphStyle] = paragraph
        attributes[.chatBubbleWidth] = textWidth + 2 * padding.width
        let block = NSMutableAttributedString(string: text + "\n", attributes: attributes)
        block.append(NSAttributedString(string: "\n", attributes: Self.body))
        return block
    }

    func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        guard let paragraph = (textElement as? NSTextParagraph)?.attributedString, paragraph.length > 0,
              let width = paragraph.attribute(.chatBubbleWidth, at: 0, effectiveRange: nil) as? CGFloat
        else { return NSTextLayoutFragment(textElement: textElement, range: textElement.elementRange) }
        return BubbleLayoutFragment(textElement: textElement, width: width, padding: Self.bubblePadding.height)
    }

    /// A tool or thinking row: its text's first line names it through `title`, and the rest shows when it is open.
    private func renderDisclosure(
        _ message: ChatMessage, title: (String) -> String, body: [NSAttributedString.Key: Any]
    ) -> NSAttributedString {
        let parts = message.text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            .map(String.init)
        let name = title(parts.first ?? "")
        let isOpen = expandedRows.contains(message.id)
        var attributes = Self.label
        attributes[.link] = URL(string: "\(Self.toolScheme):\(message.id)")
        let row = NSMutableAttributedString(string: "\(isOpen ? "▾" : "▸") \(name)\n", attributes: attributes)
        if isOpen, parts.count > 1, !parts[1].isEmpty {
            row.append(NSAttributedString(string: parts[1] + "\n", attributes: body))
        }
        row.append(NSAttributedString(string: "\n", attributes: Self.body))
        return row
    }

    /// Consecutive tool calls form one run in the launcher; every other message is a run of its own.
    private func runs(of messages: [ChatMessage]) -> [[ChatMessage]] {
        messages.reduce(into: []) { runs, message in
            if style == .launcher, message.role == .tool, runs.last?.last?.role == .tool {
                runs[runs.count - 1].append(message)
            } else {
                runs.append([message])
            }
        }
    }

    /// The tools' names and a count badge on one line; open, the run's own tool rows follow it.
    private func renderToolGroup(_ tools: [ChatMessage]) -> NSAttributedString {
        // Apart from the first tool's own id, so opening the run leaves that tool's row closed.
        let id = "run-\(tools[0].id)"
        var attributes = Self.body
        attributes[.foregroundColor] = Tokens.textSecondary
        attributes[.link] = URL(string: "\(Self.toolScheme):\(id)")
        let row = NSMutableAttributedString()
        let symbol = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            .applying(.init(paletteColors: [Tokens.textSecondary]))
        if let icon = NSImage(systemSymbolName: "wrench.and.screwdriver", accessibilityDescription: "Tools")?
            .withSymbolConfiguration(symbol) {
            row.append(Self.attachment(icon, attributes: attributes))
            var gap = attributes
            gap[.kern] = 2
            row.append(NSAttributedString(string: " ", attributes: gap))
        }
        var names: [String] = []
        for tool in tools {
            let name = tool.text.prefix { $0 != "\n" }
            if !names.contains(String(name)) { names.append(String(name)) }
        }
        row.append(NSAttributedString(string: names.joined(separator: ", ") + " ", attributes: attributes))
        row.append(Self.attachment(Self.badge(tools.count), attributes: attributes))
        row.append(NSAttributedString(string: "\n", attributes: Self.body))
        if expandedRows.contains(id) {
            for tool in tools { row.append(renderDisclosure(tool, title: { $0 }, body: Self.code)) }
        } else {
            row.append(NSAttributedString(string: "\n", attributes: Self.body))
        }
        return row
    }

    private static func attachment(_ image: NSImage, attributes: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let attachment = NSTextAttachment()
        attachment.image = image
        let capHeight = (attributes[.font] as? NSFont)?.capHeight ?? 0
        attachment.bounds = NSRect(x: 0, y: ((capHeight - image.size.height) / 2).rounded(),
                                   width: image.size.width, height: image.size.height)
        let text = NSMutableAttributedString(attachment: attachment)
        text.addAttributes(attributes, range: NSRange(location: 0, length: text.length))
        return text
    }

    /// A pill with the count, drawn once per redraw with the current appearance's colors.
    private static func badge(_ count: Int) -> NSImage {
        let text = NSAttributedString(string: "\(count)", attributes: [
            .font: Tokens.inter(size: 12, weight: 500), .foregroundColor: Tokens.textSecondary
        ])
        let size = NSSize(width: max(19, ceil(text.size().width) + 10), height: 17)
        return NSImage(size: size, flipped: false) { rect in
            Tokens.selection10.setFill()
            NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
            let textSize = text.size()
            text.draw(at: NSPoint(x: (rect.width - textSize.width) / 2, y: (rect.height - textSize.height) / 2))
            return true
        }
    }

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        guard let url = link as? URL, url.scheme == Self.toolScheme else { return false }
        let id = String(url.absoluteString.dropFirst(Self.toolScheme.count + 1))
        if expandedRows.remove(id) == nil { expandedRows.insert(id) }
        show(messages, draft: draft, thinking: thinking)
        return true
    }
}

extension ChatTranscriptView {
    private static let body: [NSAttributedString.Key: Any] = [
        .font: Tokens.inter(size: 14, weight: 400), .foregroundColor: Tokens.textPrimary
    ]
    private static let label: [NSAttributedString.Key: Any] = [
        .font: Tokens.inter(size: 12, weight: 600), .foregroundColor: Tokens.textSecondary
    ]
    private static let thought: [NSAttributedString.Key: Any] = [
        .font: Tokens.inter(size: 13, weight: 400), .foregroundColor: Tokens.textSecondary
    ]
    private static let code: [NSAttributedString.Key: Any] = [
        .font: Tokens.mono(size: 12.5), .foregroundColor: Tokens.textPrimary, .backgroundColor: Tokens.surface
    ]

    /// Prose goes through `AttributedString(markdown:)` with its inline styles; fenced code keeps JetBrains Mono.
    static func markdown(_ text: String) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (index, block) in ChatMarkdown.blocks(text).enumerated() {
            if index > 0 { result.append(NSAttributedString(string: "\n", attributes: body)) }
            result.append(render(block))
        }
        return result
    }

    private static func render(_ block: ChatMarkdown.Block) -> NSAttributedString {
        switch block {
        case .code(let code): NSAttributedString(string: code, attributes: Self.code)
        case .prose(let prose): inline(prose)
        }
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

private extension NSAttributedString.Key {
    /// On a user message in the launcher: the width of the bubble drawn behind it.
    static let chatBubbleWidth = NSAttributedString.Key("helm.chatBubbleWidth")
}

/// A user message's bubble: `width` wide at the text container's trailing edge, from `padding` above its first line
/// to `padding` below its last, filled with `selection5`.
private final class BubbleLayoutFragment: NSTextLayoutFragment {
    private static let radius: CGFloat = 12
    private let width: CGFloat
    private let padding: CGFloat

    init(textElement: NSTextElement, width: CGFloat, padding: CGFloat) {
        self.width = width
        self.padding = padding
        super.init(textElement: textElement, range: textElement.elementRange)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// In fragment coordinates.
    private var bubbleRect: CGRect {
        let lines = textLineFragments.filter { $0.characterRange.length > 0 }
        guard let top = lines.first?.typographicBounds.minY, let bottom = lines.last?.typographicBounds.maxY else {
            return .zero
        }
        let trailing = (textLayoutManager?.textContainer?.size.width ?? 0) - layoutFragmentFrame.minX
        return CGRect(x: trailing - width, y: top - padding, width: width, height: bottom - top + 2 * padding)
    }

    override var renderingSurfaceBounds: CGRect {
        super.renderingSurfaceBounds.union(bubbleRect)
    }

    override func draw(at point: CGPoint, in context: CGContext) {
        Tokens.selection5.setFill()
        NSBezierPath(
            roundedRect: bubbleRect.offsetBy(dx: point.x, dy: point.y), xRadius: Self.radius, yRadius: Self.radius
        ).fill()
        super.draw(at: point, in: context)
    }
}
