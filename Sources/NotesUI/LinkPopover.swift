import AppKit
import NotesCore
import SwiftUI

/// LinkPopover.tsx: an `NSPopover` above the link or selection; view mode for an existing link, edit mode otherwise.
/// Its window takes key, so Enter and Esc inside it never reach the editor or the keymap.
@MainActor @Observable
final class LinkPopover {
    // ponytail: one notes window, so one popover, like EditorState.shared.
    static let shared = LinkPopover()

    /// The linked run (view mode) or the range to link (edit mode).
    private(set) var range = NSRange()
    private(set) var href = ""
    var isEditing = false
    var value = ""
    private(set) var zoom = Zoom.default
    @ObservationIgnored private weak var textView: NotesTextView?
    @ObservationIgnored private lazy var popover: NSPopover = {
        let popover = NSPopover()
        popover.behavior = .transient
        let host = NSHostingController(rootView: LinkPopoverView(model: self))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        return popover
    }()

    /// Opens `href` in its app; a toast when nothing can.
    static func openLink(_ href: String) {
        guard let url = URL(string: href), NSWorkspace.shared.open(url) else {
            return ToastCenter.shared.show(title: "Failed to open link", variant: .failure)
        }
    }

    /// ⌘L / the pill's Link button / Format › Link: a caret expands to its word; a range inside a link shows the link,
    /// anything else edits a new one prefilled with the text if it is a link.
    func open() {
        guard let textView = EditorState.shared.textView else { return }
        let selection = textView.selectedRange()
        guard let range = selection.length > 0 ? selection : textView.wordRange(at: selection.location) else {
            return ToastCenter.shared.show(
                title: "Select text to add a link", message: "Place the cursor inside a word or select text first.",
                variant: .failure
            )
        }
        textView.setSelectedRange(range)
        if let link = textView.link(covering: range) {
            return show(link.range, href: link.href, editing: false, in: textView)
        }
        let text = (textView.string as NSString).substring(with: range).replacingOccurrences(of: "\n", with: " ")
        show(range, href: Format.normalizeLink(text) ?? "", editing: true, in: textView)
    }

    func show(_ range: NSRange, href: String, editing: Bool, in textView: NotesTextView) {
        self.range = range
        self.href = href
        value = href
        isEditing = editing
        zoom = textView.zoom
        self.textView = textView
        guard let window = textView.window else { return }
        let screenRect = textView.firstRect(forCharacterRange: range, actualRange: nil)
        let rect = textView.convert(window.convertFromScreen(screenRect), from: nil)
        popover.show(relativeTo: rect, of: textView, preferredEdge: .minY)
    }

    /// Empty unlinks; anything else must normalise to a link.
    func save() {
        let input = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return unlink() }
        guard let href = Format.normalizeLink(input) else {
            return ToastCenter.shared.show(
                title: "Invalid link", message: "Enter a valid URL or deeplink.", variant: .failure
            )
        }
        textView?.setLink(href, in: range)
        close()
    }

    func unlink() {
        textView?.setLink(nil, in: range)
        close()
    }

    func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(href, forType: .string)
        ToastCenter.shared.show(title: "Link copied to clipboard", variant: .success)
        close()
    }

    func openLink() {
        Self.openLink(href)
        close()
    }

    /// The editor gets focus back.
    func close() {
        popover.close()
        textView?.window?.makeFirstResponder(textView)
    }
}

private struct LinkPopoverView: View {
    @Bindable var model: LinkPopover
    @FocusState private var isFieldFocused: Bool
    /// View mode has no field; the row itself takes focus so the popover's window becomes key and Enter/Esc land here.
    @FocusState private var isRowFocused: Bool

    var body: some View {
        Group {
            if model.isEditing {
                HStack(spacing: 4) {
                    TextField("Enter a link…", text: $model.value)
                        .textFieldStyle(.plain)
                        .lineLimit(1)
                        .focused($isFieldFocused)
                        .onSubmit(model.save)
                        .onAppear { isFieldFocused = true }
                        .padding(.horizontal, 4)
                    divider
                    iconButton("checkmark", "Save", action: model.save)
                    iconButton("trash", "Unlink", action: model.unlink)
                }
            } else {
                HStack(spacing: 4) {
                    Button { model.isEditing = true } label: {
                        Text(model.href)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.horizontal, 4)
                            .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(FormatButtonStyle())
                    divider
                    iconButton("pencil", "Edit link") { model.isEditing = true }
                    iconButton("doc.on.clipboard", "Copy", action: model.copy)
                    iconButton("arrow.up.right", "Open Link", action: model.openLink)
                    iconButton("trash", "Unlink", action: model.unlink)
                }
                .focusable()
                .focused($isRowFocused)
                .focusEffectDisabled()
                .onAppear { isRowFocused = true }
            }
        }
        .font(.system(size: 13))
        .padding(6)
        .frame(width: 280 * model.zoom)
        .onExitCommand(perform: model.close)
    }

    private var divider: some View {
        Divider().frame(height: 16)
    }

    private func iconButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(FormatButtonStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}

// The editor side: word and link ranges, link edits, link clicks.
extension NotesTextView {
    /// LinkPopover.tsx `wordAt`: the whitespace-delimited word around `location` within its paragraph; nil between
    /// spaces.
    func wordRange(at location: Int) -> NSRange? {
        let string = string as NSString
        let start = string.paragraphRange(for: NSRange(location: location, length: 0)).location
        let paragraph = start..<contentEnd(of: location)
        let isWord = { (index: Int) in
            paragraph.contains(index)
                && Unicode.Scalar(string.character(at: index)).map { !$0.properties.isWhitespace } ?? true
        }
        var lower = location
        var upper = location
        while isWord(lower - 1) { lower -= 1 }
        while isWord(upper) { upper += 1 }
        return lower < upper ? NSRange(location: lower, length: upper - lower) : nil
    }

    /// LinkPopover.tsx `linkInRange`: the link run at `range`'s start when it covers the whole range.
    func link(covering range: NSRange) -> (range: NSRange, href: String)? {
        guard range.length > 0, let textStorage else { return nil }
        var link = NSRange()
        let all = NSRange(location: 0, length: textStorage.length)
        guard let href = textStorage.attribute(.noteLink, at: range.location, longestEffectiveRange: &link, in: all)
            as? String, NSMaxRange(link) >= NSMaxRange(range)
        else { return nil }
        return (link, Format.normalizeLink(href) ?? href)
    }

    /// Sets `href` on `range`, or removes the link with nil, as one edit.
    func setLink(_ href: String?, in range: NSRange) {
        guard range.length > 0, let textStorage, shouldChangeText(in: range, replacementString: nil) else { return }
        if let href {
            textStorage.addAttribute(.noteLink, value: href, range: range)
        } else {
            textStorage.removeAttribute(.noteLink, range: range)
        }
        didChangeText()
    }

    /// A mouse-down on a link character: with ⌘ it opens the link; otherwise the click places the caret as usual, then
    /// the popover shows the link. False anywhere else.
    func clickLink(_ event: NSEvent) -> Bool {
        guard let screenPoint = window?.convertPoint(toScreen: event.locationInWindow) else { return false }
        let index = characterIndex(for: screenPoint)
        guard index < (string as NSString).length,
              firstRect(forCharacterRange: NSRange(location: index, length: 1), actualRange: nil).contains(screenPoint),
              let link = link(covering: NSRange(location: index, length: 1))
        else { return false }
        if event.modifierFlags.contains(.command) {
            LinkPopover.openLink(link.href)
            return true
        }
        super.mouseDown(with: event)
        if isEditable, selectedRange().length == 0 {
            LinkPopover.shared.show(link.range, href: link.href, editing: false, in: self)
        }
        return true
    }
}
