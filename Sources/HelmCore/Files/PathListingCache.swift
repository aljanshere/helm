import Foundation
import os

/// The last listed folder's children, so typing within one folder ranks them at once. A request rereads the folder
/// off the main thread, unless a read of it is still in flight or began less than a second ago. A reread that changes
/// the listing calls `onChange` with that folder once typing pauses. So a hung volume holds one read at most and never
/// delays the reads of other folders.
@MainActor
public final class PathListingCache {
    /// One read, so a landing read can tell whether it is still the folder's current one.
    private final class Read: Sendable {}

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
    /// A Tab pressed before its folder's listing landed. It runs once that listing lands and shows, unless another
    /// folder was asked for or the field changed since, so a later landing never completes text Tab was not pressed on.
    private var waiter: (folder: URL, run: () -> Void)?
    /// The redraw `onChange` makes asks for the folder again and gets the cache only, so a folder that keeps changing
    /// never rereads in a loop.
    private var isNotifying = false

    public init(onChange: @escaping (URL) -> Void) {
        self.onChange = onChange
    }

    /// The last read's folder and start, so typing within one folder rereads it at most once a second: a reread of
    /// 20,000 children takes over 100 ms of CPU, which slowed every key.
    private var lastRead: (folder: URL, at: TimeInterval)?

    /// The cached children of `folder`, or nil until its first read lands or when it cannot be read.
    public func listing(for folder: URL) -> PathListing? {
        wanted = folder
        if waiter?.folder != folder { waiter = nil }
        // This redraw shows the cache, so a landed listing needs no redraw of its own.
        pendingChange?.work.cancel()
        pendingChange = nil
        let shown = cached?.folder == folder ? cached?.listing : nil
        let now = ProcessInfo.processInfo.systemUptime
        lastAsked = now
        // A read of a folder typed past lands nowhere, so only a listed folder skips a reread.
        let isFresh = cached?.folder == folder && lastRead.map { $0.folder == folder && now - $0.at < 1 } ?? false
        if !isFresh, !isNotifying, reads[folder] == nil {
            lastRead = (folder, now)
            read(folder, shown: shown)
        }
        return shown
    }

    /// The next request rereads at once, such as after a row's file moved to the Trash.
    public func rereadNext() {
        lastRead = nil
    }

    /// True once a read of `folder` landed, even one that found it missing or unreadable.
    public func isListed(_ folder: URL) -> Bool {
        cached?.folder == folder
    }

    /// Tab completes from the rows shown, so it redraws a landed listing at once.
    public func showLanded() {
        guard let pending = pendingChange else { return }
        pending.work.cancel()
        notify(pending.folder)
    }

    /// Runs `run` once a read of `folder` lands and its rows show, in place of an earlier waiter.
    public func whenListed(_ folder: URL, run: @escaping () -> Void) {
        waiter = (folder, run)
    }

    /// The field changed, so a waiting Tab no longer applies.
    public func dropWaiter() {
        waiter = nil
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
            let changed = listing?.entries != shown?.entries
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.land(read, listing: listing, changed: changed, for: folder) }
            }
        }
    }

    private func land(_ read: Read, listing: PathListing?, changed: Bool, for folder: URL) {
        guard reads[folder] === read else { return }
        reads[folder] = nil
        // `changed` compares with the listing shown when the read began, which another folder may have replaced since.
        guard folder == wanted, changed || cached?.folder != folder else { return }
        cached = (folder, listing)
        if let waiter, waiter.folder == folder {
            self.waiter = nil
            pendingChange?.work.cancel()
            notify(folder)
            waiter.run()
            return
        }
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
