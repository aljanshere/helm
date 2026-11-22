import Foundation
import HelmCore
import os

/// The last listed folder's children, so typing within one folder ranks them at once. A request rereads the folder
/// off the main thread, unless a read of it is still in flight or began less than a second ago. A reread that changes
/// the listing calls `onChange` with that folder. So a hung volume holds one read at most and never delays the reads
/// of other folders.
@MainActor
final class PathListingCache {
    private let onChange: (URL) -> Void
    private let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private var cached: (folder: URL, listing: PathListing?)?
    private var reading: Set<URL> = []
    /// The folder asked for last, so a slow read of a folder typed past never replaces the current one's listing.
    private var wanted: URL?

    init(onChange: @escaping (URL) -> Void) {
        self.onChange = onChange
    }

    /// The last read's folder and start, so typing within one folder rereads it at most once a second: a reread of
    /// 20,000 children takes over 100 ms of CPU, which slowed every key.
    private var lastRead: (folder: URL, at: TimeInterval)?

    /// The cached children of `folder`, or nil until its first read lands or when it cannot be read.
    func listing(for folder: URL) -> PathListing? {
        wanted = folder
        let shown = cached?.folder == folder ? cached?.listing : nil
        let now = ProcessInfo.processInfo.systemUptime
        let isFresh = lastRead.map { $0.folder == folder && now - $0.at < 1 } ?? false
        if !isFresh, reading.insert(folder).inserted {
            lastRead = (folder, now)
            read(folder, shown: shown)
        }
        return shown
    }

    /// The next request rereads at once, such as after a row's file moved to the Trash.
    func rereadNext() {
        lastRead = nil
    }

    /// The compare and the sort run here too, because both take milliseconds in a folder of thousands.
    private func read(_ folder: URL, shown: PathListing?) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self, perfLog] in
            let start = ProcessInfo.processInfo.systemUptime
            let entries = PathLister.entries(in: folder)
            let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
            perfLog.notice("path_list_ms=\(elapsed, format: .fixed(precision: 2)) entries=\(entries?.count ?? 0)")
            let listing = entries.map(PathListing.init)
            let changed = listing?.entries != shown?.entries
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.land(listing, changed: changed, for: folder) }
            }
        }
    }

    private func land(_ listing: PathListing?, changed: Bool, for folder: URL) {
        reading.remove(folder)
        // `changed` compares with the listing shown when the read began, which another folder may have replaced since.
        guard folder == wanted, changed || cached?.folder != folder else { return }
        cached = (folder, listing)
        // The redraw asks for this folder again and gets the cache only, so a folder that keeps changing never
        // rereads in a loop.
        reading.insert(folder)
        onChange(folder)
        reading.remove(folder)
    }
}
