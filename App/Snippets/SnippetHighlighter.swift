import AppKit
import ErrorReports
import Grammars
import HelmCore
import os

/// Colors a snippet's text in the editor and the detail pane. The saved and pasted text stays plain.
@MainActor
enum SnippetHighlighter {
    private static let log = Logger(subsystem: "com.aljan.helm", category: "snippets")
    private static let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    /// Loaded on first use per language, because all eight grammars together cost about 29 MB.
    private static var highlighters: [Grammar: Highlighter] = [:]

    static func attributedString(_ text: String, language: SnippetLanguage) -> NSAttributedString {
        let storage = NSTextStorage(string: text)
        highlight(storage, language: language)
        return storage
    }

    /// Code gets the monospaced font and its grammar's colors; every placeholder gets the accent color on top.
    static func highlight(_ storage: NSTextStorage, language: SnippetLanguage, textColor: NSColor = .labelColor) {
        let start = ProcessInfo.processInfo.systemUptime
        let text = storage.string
        let font = language == .plain
            ? Tokens.inter(size: 13, weight: 400)
            : NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        storage.beginEditing()
        storage.setAttributes(
            [.font: font, .foregroundColor: textColor], range: NSRange(location: 0, length: storage.length)
        )
        for highlight in highlighter(for: language)?.highlights(in: text) ?? [] {
            guard let color = color(for: highlight.name) else { continue }
            storage.addAttribute(.foregroundColor, value: color, range: highlight.range)
        }
        for range in SnippetExpander.placeholderRanges(in: text) {
            storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: NSRange(range, in: text))
        }
        storage.endEditing()
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        perfLog.notice("""
            snippet_highlight_ms=\(elapsed, format: .fixed(precision: 2)) \
            language=\(language.rawValue, privacy: .public) length=\(storage.length)
            """)
    }

    private static func highlighter(for language: SnippetLanguage) -> Highlighter? {
        guard let grammar = Grammar(rawValue: language == .shell ? "bash" : language.rawValue) else { return nil }
        if let loaded = highlighters[grammar] { return loaded }
        do {
            let loaded = try Highlighter(grammar)
            highlighters[grammar] = loaded
            log.notice("snippet.grammar_loaded grammar=\(grammar.rawValue, privacy: .public)")
            return loaded
        } catch {
            log.reportError("""
                snippet.grammar_failed grammar=\(grammar.rawValue, privacy: .public) \(error, privacy: .public)
                """)
            return nil
        }
    }

    /// System colors, so tokens follow light and dark mode.
    private static func color(for capture: String) -> NSColor? {
        if capture.hasPrefix("string.special.key") || capture.hasPrefix("property") || capture.hasPrefix("attribute") {
            return .systemTeal
        }
        switch capture.split(separator: ".").first {
        case "keyword", "tag": return .systemPink
        case "string": return .systemRed
        case "number": return .systemPurple
        case "comment": return .secondaryLabelColor
        case "type": return .systemIndigo
        case "function": return .systemBlue
        default: return nil
        }
    }
}
