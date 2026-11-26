import AppKit
import NotesCore
import SwiftUI

/// `:` + 2 or more name characters after a space or line start suggests emoji in a row below it, while the editor
/// keeps focus. shortcut: a fixed table, no emoji database or frecency; add one if the table feels too small.
@MainActor @Observable
final class EmojiSuggestions {
    // ponytail: one notes window, so one row, like EditorState.shared.
    static let shared = EmojiSuggestions()

    static let table: [(name: String, emoji: String)] = [
        ("smile", "😄"), ("smiley", "😃"), ("grin", "😁"), ("joy", "😂"), ("rofl", "🤣"), ("wink", "😉"),
        ("blush", "😊"), ("heart_eyes", "😍"), ("kissing_heart", "😘"), ("thinking", "🤔"), ("neutral_face", "😐"),
        ("unamused", "😒"), ("roll_eyes", "🙄"), ("sob", "😭"), ("cry", "😢"), ("angry", "😠"), ("rage", "😡"),
        ("scream", "😱"), ("sunglasses", "😎"), ("sweat_smile", "😅"), ("upside_down_face", "🙃"), ("sleeping", "😴"),
        ("partying_face", "🥳"), ("star_struck", "🤩"), ("nerd_face", "🤓"), ("skull", "💀"), ("ghost", "👻"),
        ("robot", "🤖"), ("poop", "💩"), ("thumbsup", "👍"), ("thumbsdown", "👎"), ("ok_hand", "👌"), ("clap", "👏"),
        ("wave", "👋"), ("pray", "🙏"), ("muscle", "💪"), ("raised_hands", "🙌"), ("point_right", "👉"), ("eyes", "👀"),
        ("heart", "❤️"), ("broken_heart", "💔"), ("sparkles", "✨"), ("star", "⭐"), ("fire", "🔥"), ("tada", "🎉"),
        ("rocket", "🚀"), ("zap", "⚡"), ("sunny", "☀️"), ("rainbow", "🌈"), ("coffee", "☕"), ("pizza", "🍕"),
        ("beer", "🍺"), ("cake", "🍰"), ("dog", "🐶"), ("cat", "🐱"), ("unicorn", "🦄"), ("bug", "🐛"),
        ("white_check_mark", "✅"), ("x", "❌"), ("warning", "⚠️"), ("question", "❓"), ("bulb", "💡"), ("memo", "📝"),
        ("pushpin", "📌"), ("calendar", "📅"), ("lock", "🔒"), ("key", "🔑"), ("bell", "🔔"), ("100", "💯"),
        ("trophy", "🏆"), ("gift", "🎁"), ("computer", "💻"), ("link", "🔗"), ("book", "📖"), ("house", "🏠")
    ]
    static let maxItems = 7
    /// A box's side, at zoom 1.
    static let box: CGFloat = 32

    /// The lowercased name typed after `:`, and the range of `:` + name.
    struct Match: Equatable {
        let query: String
        let range: NSRange
    }

    private(set) var match: Match?
    private(set) var items: [(name: String, emoji: String)] = []
    private(set) var selectedIndex = 0
    /// The row's top-left in the window's content, top-left origin.
    private(set) var origin = CGPoint.zero
    private(set) var zoom = Zoom.default
    /// Esc hides the row until the match starts somewhere else.
    @ObservationIgnored private var dismissedLocation: Int?
    @ObservationIgnored private weak var textView: NotesTextView?

    /// `findMatch`: `paragraphPrefix` is the caret's paragraph up to the caret at `caret`.
    static func match(_ paragraphPrefix: String, caret: Int) -> Match? {
        guard let found = paragraphPrefix.firstMatch(of: /(?:^|\s):([a-z0-9_+-]{2,})$/.ignoresCase()) else {
            return nil
        }
        let length = found.1.utf16.count + 1
        return Match(query: found.1.lowercased(), range: NSRange(location: caret - length, length: length))
    }

    /// Names containing `query`, those starting with it first.
    static func suggestions(_ query: String) -> [(name: String, emoji: String)] {
        let hits = table.filter { $0.name.contains(query) }
        return Array((hits.filter { $0.name.hasPrefix(query) } + hits.filter { !$0.name.hasPrefix(query) })
            .prefix(maxItems))
    }

    /// After every selection change: an empty caret outside a code block.
    func update(_ textView: NotesTextView) {
        self.textView = textView
        let caret = textView.selectedRange()
        var next: Match?
        let isCode = if case .code = textView.currentBlock { true } else { false }
        if caret.length == 0, !textView.hasMarkedText(), !isCode {
            let string = textView.string as NSString
            let start = string.paragraphRange(for: caret).location
            next = Self.match(string.substring(with: NSRange(location: start, length: caret.location - start)),
                              caret: caret.location)
        }
        if next?.range.location != dismissedLocation { dismissedLocation = nil }
        show(next.flatMap { $0.range.location == dismissedLocation ? nil : $0 }, in: textView)
    }

    /// ←/→ select, ↑/↓ are swallowed, Enter/Tab insert, Esc dismisses; anything else goes to the editor.
    func handle(_ event: NSEvent) -> Bool {
        guard !items.isEmpty, let key = Key(rawValue: event.keyCode) else { return false }
        switch key {
        case .arrowLeft: selectedIndex = max(selectedIndex - 1, 0)
        case .arrowRight: selectedIndex = min(selectedIndex + 1, items.count - 1)
        case .arrowUp, .arrowDown: break
        case .enter, .tab: insert(items[selectedIndex].emoji)
        case .escape:
            dismissedLocation = match?.range.location
            show(nil, in: textView)
        default: return false
        }
        return true
    }

    /// Replaces `:name` with `emoji` (one undo step); the caret then follows it and the row closes.
    func insert(_ emoji: String) {
        guard let match, let textView else { return }
        textView.insertText(emoji, replacementRange: match.range)
        textView.window?.makeFirstResponder(textView)
    }

    private func show(_ match: Match?, in textView: NotesTextView?) {
        if match?.query != self.match?.query { selectedIndex = 0 }
        self.match = match
        items = match.map { Self.suggestions($0.query) } ?? []
        guard let match, let textView, let window = textView.window, let content = window.contentView else { return }
        zoom = textView.zoom
        // Below the `:`, or above its line when the row would cover the bottom bar.
        let screenRect = textView.firstRect(forCharacterRange: NSRange(location: match.range.location, length: 0),
                                            actualRange: nil)
        let line = content.convert(window.convertFromScreen(screenRect), from: nil)
        let size = CGSize(width: (CGFloat(Self.maxItems) * (Self.box + 4) + 16) * zoom, height: (Self.box + 16) * zoom)
        let below = content.bounds.height - line.minY + 4
        let fitsBelow = below + size.height <= content.bounds.height - NotesEditor.chromeInsets.bottom
        origin = CGPoint(
            x: max(min(line.minX, content.bounds.width - size.width - 8), 8),
            y: fitsBelow ? below : content.bounds.height - line.maxY - size.height - 4
        )
    }
}

/// The compact row: one box per emoji, the selected one filled and the one under the pointer lit; a mouse-down inserts.
struct EmojiSuggestionsRow: View {
    let model: EmojiSuggestions
    @State private var hovered: String?

    var body: some View {
        let side = EmojiSuggestions.box * model.zoom
        HStack(spacing: 4 * model.zoom) {
            ForEach(Array(model.items.enumerated()), id: \.element.name) { index, item in
                Text(item.emoji)
                    .font(.system(size: 22 * model.zoom))
                    .frame(width: side, height: side)
                    .background(
                        index == model.selectedIndex ? Theme.selection : hovered == item.name ? Theme.hover : .clear,
                        in: .rect(cornerRadius: 8, style: .continuous)
                    )
                    .background(PointerHover { inside in
                        if inside { hovered = item.name } else if hovered == item.name { hovered = nil }
                    })
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { _ in model.insert(item.emoji) })
                    .accessibilityLabel(item.emoji)
            }
        }
        .padding(8 * model.zoom)
        .glassEffect(in: .rect(cornerRadius: 12))
        .offset(x: model.origin.x, y: model.origin.y)
    }
}
