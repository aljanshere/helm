import AppKit
import NotesCore
import UniformTypeIdentifiers

/// commands.ts `copy`/`exportAs` and kit.ts `handlePaste`: Copy As, Copy Deeplink, Export and markdown paste.
@MainActor
enum Clipboard {
    enum ExportFormat: String, CaseIterable {
        case markdown, html, plaintext

        var title: String {
            switch self {
            case .markdown: "Markdown"
            case .html: "HTML"
            case .plaintext: "Plain Text"
            }
        }

        var fileExtension: String {
            switch self {
            case .markdown: "md"
            case .html: "html"
            case .plaintext: "txt"
            }
        }

        func render(_ blocks: [Block]) -> String {
            switch self {
            case .markdown: MarkdownSerializer.serialize(blocks)
            case .html: Clipboard.html(blocks)
            case .plaintext: MarkdownSerializer.plainText(blocks)
            }
        }
    }

    /// Keymap action ids handled here.
    static let commands: [String: @MainActor (KeymapContext) -> Void] = Dictionary(
        uniqueKeysWithValues: [("copy-deeplink", copyDeeplink)]
            + ExportFormat.allCases.map { format in ("copy-\(format.rawValue)", { @MainActor in copy(format, $0) }) }
            + ExportFormat.allCases.map { format in
                ("export-\(format.rawValue)", { @MainActor in export(format, $0) })
            }
    )

    static func deeplink(_ noteId: String) -> String {
        "notes-app://notes/\(noteId)"
    }

    static func exportFilename(_ markdown: String, _ format: ExportFormat) -> String {
        Format.untitled(markdown).replacing(/[\/:]/, with: "") + "." + format.fileExtension
    }

    /// commands.ts `selectionDoc`: the selection if non-empty, else the whole note.
    static func selectedBlocks(_ view: NotesTextView) -> [Block] {
        guard let textStorage = view.textStorage else { return [] }
        let range = view.selectedRange()
        return Bridge.blocks(from: range.length > 0 ? textStorage.attributedSubstring(from: range) : textStorage)
    }

    private static func copyDeeplink(_ context: KeymapContext) {
        guard let note = context.store.currentNote else { return }
        write(deeplink(note.id), context, toast: "Copied Deeplink")
    }

    private static func copy(_ format: ExportFormat, _ context: KeymapContext) {
        guard let blocks = context.editor.map(selectedBlocks) ?? noteBlocks(context) else { return }
        write(format.render(blocks), context, toast: "Copied as \(format.title)")
    }

    /// Without the editor (not first responder), the stored note.
    private static func noteBlocks(_ context: KeymapContext) -> [Block]? {
        context.store.currentNote.map { MarkdownParser.parse($0.text) }
    }

    private static func write(_ text: String, _ context: KeymapContext, toast: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        context.store.onToast(toast, nil, .success)
    }

    private static func export(_ format: ExportFormat, _ context: KeymapContext) {
        guard let blocks = context.editor?.textStorage.map(Bridge.blocks) ?? noteBlocks(context),
              let window = context.window
        else { return }
        let store = context.store
        let data = format.render(blocks)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = exportFilename(MarkdownSerializer.serialize(blocks), format)
        panel.allowedContentTypes = [UTType(filenameExtension: format.fileExtension)].compactMap(\.self)
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try data.write(to: url, atomically: true, encoding: .utf8)
                store.onToast("Exported as \(format.title)", nil, .success)
            } catch {
                store.onToast("Failed to export", error.localizedDescription, .failure)
            }
        }
    }

    // MARK: - Paste detection (kit.ts)

    static func looksLikeMarkdown(_ text: String) -> Bool {
        text.prefixMatch(of: /#|[-*] |\d+\. |> |```/) != nil || text.contains(/\*\*|\[[^\]\n]+\]\([^)\s]+\)/)
    }

    static func hasHTMLBlocks(_ html: String) -> Bool {
        html.contains(/<(p|div|h[1-6]|ul|ol|li|pre|blockquote|table|tr|hr)\b/.ignoresCase())
    }

    // MARK: - HTML

    nonisolated static func html(_ blocks: [Block]) -> String {
        blocks.map { block in
            switch block {
            case let .paragraph(content): "<p>" + html(content) + "</p>"
            case let .heading(level, content): "<h\(level)>" + html(content) + "</h\(level)>"
            case let .quote(content): "<blockquote><p>" + html(content) + "</p></blockquote>"
            case let .list(kind, items): list(kind == .ordered ? "ol" : "ul", items)
            case let .code(language, code):
                "<pre><code" + (language.map { " class=\"language-\(escape($0))\"" } ?? "") + ">" + escape(code)
                    + "</code></pre>"
            case .rule: "<hr>"
            }
        }.joined(separator: "\n")
    }

    /// Item indents become nested lists inside the previous item.
    private nonisolated static func list(_ tag: String, _ items: [ListItem]) -> String {
        var out = ""
        var depth = -1
        for item in items {
            if item.indent > depth {
                while depth < item.indent {
                    if depth >= 0, out.hasSuffix("</li>") { out.removeLast(5) }
                    out += "<\(tag)>"
                    depth += 1
                }
            } else {
                while depth > item.indent {
                    out += "</\(tag)></li>"
                    depth -= 1
                }
            }
            let checkbox = item.checked.map { "<input type=\"checkbox\" disabled\($0 ? " checked" : "")> " } ?? ""
            out += "<li>" + checkbox + html(item.content) + "</li>"
        }
        while depth > 0 {
            out += "</\(tag)></li>"
            depth -= 1
        }
        return out + "</\(tag)>"
    }

    private nonisolated static func html(_ inlines: [Inline]) -> String {
        inlines.map { inline in
            switch inline {
            case let .text(text): escape(text)
            case let .code(code): "<code>" + escape(code) + "</code>"
            case let .bold(content): "<strong>" + html(content) + "</strong>"
            case let .italic(content): "<em>" + html(content) + "</em>"
            case let .strike(content): "<s>" + html(content) + "</s>"
            case let .underline(content): "<u>" + html(content) + "</u>"
            case let .link(href, content): "<a href=\"" + escape(href) + "\">" + html(content) + "</a>"
            case .softBreak, .hardBreak: "<br>"
            }
        }.joined()
    }

    private nonisolated static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
}

// Overrides live here because NotesTextView.swift is at the file-length limit.
extension NotesTextView {
    override func paste(_ sender: Any?) {
        if !pasteMarkdown(from: .general) { super.paste(sender) }
    }

    /// kit.ts `handlePaste`: plain text that looks like markdown, outside a code block and without rich block content,
    /// is parsed and inserted as one undoable edit. False: paste plain text instead.
    func pasteMarkdown(from pasteboard: NSPasteboard) -> Bool {
        guard let text = pasteboard.string(forType: .string), Clipboard.looksLikeMarkdown(text),
              pasteboard.data(forType: .rtf) == nil, !Clipboard.hasHTMLBlocks(pasteboard.string(forType: .html) ?? ""),
              let textStorage
        else { return false }
        if case .code = currentBlock { return false }
        let inserted = Bridge.fromMarkdown(text, zoom: zoom)
        let range = selectedRange()
        guard shouldChangeText(in: range, replacementString: inserted.string) else { return true }
        textStorage.replaceCharacters(in: range, with: inserted)
        didChangeText()
        setSelectedRange(NSRange(location: range.location + inserted.length, length: 0))
        return true
    }

    /// Copy, cut and drag write plain text plus HTML, so other apps keep the formatting.
    override func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        guard let textStorage else { return false }
        let blocks = Bridge.blocks(from: textStorage.attributedSubstring(from: selectedRange()))
        pboard.declareTypes([.string, .html], owner: nil)
        return pboard.setString(MarkdownSerializer.plainText(blocks), forType: .string)
            && pboard.setString(Clipboard.html(blocks), forType: .html)
    }
}
