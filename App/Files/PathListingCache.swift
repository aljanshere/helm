import Foundation
import HelmCore
import os

/// The last listed folder's children, so typing within one folder ranks them at once. A request rereads the folder
/// off the main thread, unless a read of it is still in flight or began less than a second ago. A reread that changes
/// the listing calls `onChange` with that folder once typing pauses. So a hung volume holds one read at most and never
/// delays the reads of other folders.
@MainActor
final class PathListingCache {
    /// One read's result. Its hop to the main thread lands it, unless Tab waited for it and landed it first.
    private final class Read: @unchecked Sendable {
        let done = DispatchSemaphore(value: 0)
        /// Set once, before `done` signals.
        var result: (listing: PathListing?, changed: Bool)?
    }

    /// A landed listing redraws once no folder was asked for this long, as when typing pauses. A redraw between two
    /// keys delayed the next key by about 20 ms, so while keys keep coming the next key shows the listing instead.
    private static let quiet: TimeInterval = 0.1

    private let onChange: (URL) -> Void
    private let perfLog = Logger(subsystem: "com.aljan.helm", category: "perf")
    private var cached: (folder: URL, listing: PathListing?)?
    private var reads: [URL: Read] = [:]
    /// The folder asked for last, so a slow read of a folder typed past never replaces the current one's listing.
    private var wanted: URL?
    private var lastAsked: TimeInterval = 0
    private var pendingChange: (folder: URL, work: DispatchWorkItem)?
    /// The redraw `onChange` makes asks for the folder again and gets the cache only, so a folder that keeps changing
    /// never rereads in a loop.
    private var isNotifying = false

    init(onChange: @escaping (URL) -> Void) {
        self.onChange = onChange
    }

    /// The last read's folder and start, so typing within one folder rereads it at most once a second: a reread of
    /// 20,000 children takes over 100 ms of CPU, which slowed every key.
    private var lastRead: (folder: URL, at: TimeInterval)?

    /// The cached children of `folder`, or nil until its first read lands or when it cannot be read.
    func listing(for folder: URL) -> PathListing? {
        wanted = folder
        // This redraw shows the cache, so a landed listing needs no redraw of its own.
        pendingChange?.work.cancel()
        pendingChange = nil
        let shown = cached?.folder == folder ? cached?.listing : nil
        let now = ProcessInfo.processInfo.systemUptime
        lastAsked = now
        let isFresh = lastRead.map { $0.folder == folder && now - $0.at < 1 } ?? false
        if !isFresh, !isNotifying, reads[folder] == nil {
            lastRead = (folder, now)
            read(folder, shown: shown)
        }
        return shown
    }

    /// The next request rereads at once, such as after a row's file moved to the Trash.
    func rereadNext() {
        lastRead = nil
    }

    /// Tab completes from the rows shown, so it lands a read of `folder` still in flight, waiting up to a quarter
    /// second, and redraws a landed listing at once.
    func settle(_ folder: URL) {
        if let read = reads[folder], read.done.wait(timeout: .now() + 0.25) == .success { land(read, for: folder) }
        guard let pending = pendingChange else { return }
        pending.work.cancel()
        notify(pending.folder)
    }

    /// The compare and the sort run here too, because both take milliseconds in a folder of thousands.
    private func read(_ folder: URL, shown: PathListing?) {
        let read = Read()
        reads[folder] = read
        DispatchQueue.global(qos: .userInitiated).async { [weak self, perfLog] in
            let start = ProcessInfo.processInfo.systemUptime
            let entries = PathLister.entries(in: folder)
            let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
            perfLog.notice("path_list_ms=\(elapsed, format: .fixed(precision: 2)) entries=\(entries?.count ?? 0)")
            let listing = entries.map(PathListing.init)
            read.result = (listing, listing?.entries != shown?.entries)
            read.done.signal()
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.land(read, for: folder) }
            }
        }
    }

    private func land(_ read: Read, for folder: URL) {
        guard reads[folder] === read, let result = read.result else { return }
        reads[folder] = nil
        // `changed` compares with the listing shown when the read began, which another folder may have replaced since.
        guard folder == wanted, result.changed || cached?.folder != folder else { return }
        cached = (folder, result.listing)
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.notify(folder) } }
        pendingChange = (folder, work)
        let wait = max(0, lastAsked + Self.quiet - ProcessInfo.processInfo.systemUptime)
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }

    private func notify(_ folder: URL) {
        pendingChange = nil
        isNotifying = true
        onChange(folder)
        isNotifying = false
    }
}
