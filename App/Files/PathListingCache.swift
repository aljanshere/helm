import Foundation
import HelmCore
import os

/// The last listed folder's children, so typing within one folder ranks them at once. Every request also rereads the
/// folder off the main thread, and a reread that changes the listing calls `onChange` with that folder. A folder
/// with a read in flight starts no second one, so a hung volume holds one read at most.
@MainActor
final class PathListingCache {
    var onChange: (URL) -> Void = { _ in }
    private let queue = DispatchQueue(label: "com.aljan.helm.path-listing", qos: .utility)
    private let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private var cached: (folder: URL, entries: [PathEntry]?)?
    private var reading: Set<URL> = []
    /// The folder asked for last, so a slow read of a folder typed past never replaces the current one's listing.
    private var wanted: URL?

    /// The cached children of `folder`, or nil until its first read lands or when it cannot be read.
    func entries(for folder: URL) -> [PathEntry]? {
        wanted = folder
        if reading.insert(folder).inserted { read(folder) }
        return cached?.folder == folder ? cached?.entries : nil
    }

    private func read(_ folder: URL) {
        queue.async { [weak self, perfLog] in
            let start = ProcessInfo.processInfo.systemUptime
            let entries = PathLister.entries(in: folder)
            let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
            perfLog.notice("path_list_ms=\(elapsed, format: .fixed(precision: 2)) entries=\(entries?.count ?? 0)")
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.land(entries, for: folder) }
            }
        }
    }

    private func land(_ entries: [PathEntry]?, for folder: URL) {
        reading.remove(folder)
        guard folder == wanted else { return }
        let shown = cached?.folder == folder ? cached?.entries : nil
        cached = (folder, entries)
        guard entries != shown else { return }
        // The redraw asks for this folder again and gets the cache only, so a folder that keeps changing never
        // rereads in a loop.
        reading.insert(folder)
        onChange(folder)
        reading.remove(folder)
    }
}
