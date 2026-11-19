import AppKit
import HelmCore
import os

/// Reads one pasteboard change and stores it. Runs off the main thread, so a 10 MB copy or a large image never
/// stalls the launcher.
enum ClipboardCapture {
    enum Outcome: Sendable {
        case stored(ClipboardEntry)
        case skipped(ClipboardSkip)
        /// Another copy landed while this one was read; the next poll reads it.
        case superseded
    }

    private static let log = Logger(subsystem: "com.aljan.helm", category: "clipboard")
    private static let storedTypes = [ClipboardType.plainText, ClipboardType.rtf, ClipboardType.html, ClipboardType.png]

    nonisolated static func capture(
        changeCount: Int, sourceBundleID: String?, ignoredApps: Set<String>, skipSecrets: Bool,
        into repository: ClipboardRepository
    ) throws -> Outcome {
        let pasteboard = NSPasteboard.general
        let items = pasteboard.pasteboardItems ?? []
        let types = Set(items.flatMap(\.types).map(\.rawValue))
        if let skip = ClipboardClassifier.skip(types: types, sourceBundleID: sourceBundleID, ignoredApps: ignoredApps) {
            return .skipped(skip)
        }
        let copy = ClipboardCopy(representations: representations(of: items), sourceBundleID: sourceBundleID)
        guard pasteboard.changeCount == changeCount else { return .superseded }
        switch ClipboardClassifier.classify(copy, skipSecrets: skipSecrets) {
        case .success(let candidate): return .stored(try repository.save(candidate))
        case .failure(let skip): return .skipped(skip)
        }
    }

    /// The first item's stored types, a TIFF as PNG, and every item's file URL, one per line.
    private nonisolated static func representations(of items: [NSPasteboardItem]) -> [ClipboardRepresentation] {
        let fileURLs = items.compactMap { $0.string(forType: .fileURL) }
        if !fileURLs.isEmpty {
            let lines = Data(fileURLs.joined(separator: "\n").utf8)
            return [ClipboardRepresentation(uti: ClipboardType.fileURL, data: lines)]
        }
        guard let item = items.first else { return [] }
        var found = storedTypes.compactMap { uti in
            item.data(forType: NSPasteboard.PasteboardType(uti)).map { ClipboardRepresentation(uti: uti, data: $0) }
        }
        if !found.contains(where: { $0.uti == ClipboardType.png }), let tiff = item.data(forType: .tiff),
           let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            found.append(ClipboardRepresentation(uti: ClipboardType.png, data: png))
        }
        return found
    }

    static func describe(_ outcome: Outcome, elapsedMilliseconds: Double) {
        switch outcome {
        case .stored(let entry):
            log.notice("""
                clipboard.stored kind=\(entry.kind.rawValue, privacy: .public) copies=\(entry.copyCount) \
                clipboard_store_ms=\(elapsedMilliseconds, format: .fixed(precision: 2))
                """)
        case .skipped(let reason):
            log.notice("clipboard.skipped reason=\(reason.rawValue, privacy: .public)")
        case .superseded:
            log.notice("clipboard.superseded")
        }
    }
}
