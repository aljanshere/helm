import CoreServices
import ErrorReports
import Foundation
import HelmCore
import os

/// Runs one search at a time on its own serial queue. Starting a search stops the running one, and Spotlight posts
/// each query's notifications on the same queue, so a stopped search never reports.
final class SpotlightQuery: @unchecked Sendable {
    // shortcut: the 200 cap keeps any 200 of the week's used files, sort in the query once a week holds more.
    static let recentFilesPredicate = "kMDItemLastUsedDate >= $time.today(-7)"
    /// A search lists this many rows at most, and a query stops once it has handed over as many. The stop comes
    /// from here, not from `MDQuerySetMaxCount`, which made a capped query hand over its first rows several times
    /// later.
    private static let maxCount = 200
    private static let finished = kMDQueryDidFinishNotification as String

    /// The queries of one search, the closest first, which all run at once.
    private struct Search {
        let ticket: Int
        let queries: [MDQuery]
        /// How many rows of each query are read, or nil once the query has finished or stopped.
        var read: [Int?]
        var matches: FileMatches
        let predicates: String
        let onRows: (FileMatches, Bool) -> Void
    }

    private let queue = DispatchQueue(label: "com.aljan.helm.spotlight", qos: .userInitiated)
    private let log = Logger(subsystem: "com.aljan.helm", category: "files")
    private let home = FileManager.default.homeDirectoryForCurrentUser
    /// Spotlight indexes the Trash, so a file moved there would come back as a row.
    private let trash = FileManager.default.homeDirectoryForCurrentUser.path + "/.Trash/"
    /// Read and written only on `queue`.
    private var running: Search?
    /// The number of the newest search asked for. `start` and `stop` raise it from the caller's thread, so a read
    /// of a batch on `queue`, which takes about 1 ms a row in the test VM, can give up for a search nobody wants.
    private let wanted = OSAllocatedUnfairLock(initialState: 0)
    private var observers: [NSObjectProtocol] = []

    init() {
        observers = [kMDQueryProgressNotification as String, Self.finished].map { name in
            NotificationCenter.default.addObserver(
                forName: Notification.Name(name), object: nil, queue: nil
            ) { [weak self] in self?.read($0.object as AnyObject, finished: $0.name.rawValue == Self.finished) }
        }
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// Runs the predicates at once; they list the closest names first. `onRows` gets the rows found so far, in
    /// `FileMatches` order for `text`, each time new ones arrive, and with `isLast` once every query has finished or
    /// stopped. Spotlight finds the first names in a few milliseconds but needs up to a second to finish, so the
    /// rows show as they arrive.
    func start(
        _ predicates: [String], text: String, onRows: @escaping @Sendable (FileMatches, _ isLast: Bool) -> Void
    ) {
        let ticket = wanted.withLock { number in
            number += 1
            return number
        }
        queue.async { [self] in
            stopRunning()
            // A search that a newer start or stop already replaced makes no queries.
            guard isWanted(ticket) else { return }
            let joined = predicates.joined(separator: " ; ")
            let matches = FileMatches(text: text, limit: Self.maxCount)
            let queries = predicates.compactMap { MDQueryCreate(kCFAllocatorDefault, $0 as CFString, nil, nil) }
            guard queries.count == predicates.count else {
                log.reportError("mdquery.create failed created=\(queries.count) of=\(predicates.count)")
                return onRows(matches, true)
            }
            running = Search(
                ticket: ticket, queries: queries, read: queries.map { _ in 0 }, matches: matches,
                predicates: joined, onRows: onRows
            )
            log.notice("mdquery.start predicate=\(joined, privacy: .public)")
            for query in queries {
                // By default a query hands over nothing for 200 ms, which is all of most searches. Reading a row's
                // path takes about 1 ms in the test VM, so the first batch is only as many rows as root search shows.
                var batching = MDQueryGetBatchingParameters(query)
                (batching.first_max_num, batching.first_max_ms) = (RootSearch.fileLimit, 10)
                (batching.progress_max_num, batching.progress_max_ms) = (Self.maxCount, 100)
                MDQuerySetBatchingParameters(query, batching)
                MDQuerySetSearchScope(query, [home.path, "/Applications"] as CFArray, 0)
                MDQuerySetDispatchQueue(query, queue)
                guard MDQueryExecute(query, 0) else {
                    log.reportError("mdquery.execute failed queries=\(queries.count)")
                    stopRunning()
                    return onRows(matches, true)
                }
            }
        }
    }

    func stop() {
        wanted.withLock { $0 += 1 }
        queue.async { [self] in stopRunning() }
    }

    private func isWanted(_ ticket: Int) -> Bool {
        wanted.withLock { $0 == ticket }
    }

    /// On `queue`: adds the rows the query found since its last notification. A query that reaches the cap stops,
    /// and so do the wider ones after it, whose other rows would all rank below the rows it found.
    private func read(_ notified: AnyObject?, finished: Bool) {
        guard var search = running, let index = search.queries.firstIndex(where: { $0 === notified }),
              let from = search.read[index] else { return }
        let query = search.queries[index]
        let count = max(MDQueryGetResultCount(query), from)
        let found = results(of: query, in: from..<count, ticket: search.ticket)
        // The read gave up for a replaced search. Its `stopRunning` waits on `queue` and stops the queries.
        guard isWanted(search.ticket) else { return }
        let grew = search.matches.add(found)
        search.read[index] = count
        let ended = count >= Self.maxCount ? Array(index..<search.queries.count) : finished ? [index] : []
        for ended in ended where search.read[ended] != nil {
            MDQueryStop(search.queries[ended])
            search.read[ended] = nil
        }
        let isLast = search.read.allSatisfy { $0 == nil }
        running = isLast ? nil : search
        if grew || isLast { search.onRows(search.matches, isLast) }
    }

    /// Stops early once `ticket` is no longer the wanted search, so a new search does not wait for this read.
    private func results(of query: MDQuery, in range: Range<Int>, ticket: Int) -> [FileResult] {
        var found: [FileResult] = []
        for index in range {
            guard isWanted(ticket) else { break }
            guard let raw = MDQueryGetResultAtIndex(query, index) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String, !path.hasPrefix(trash) else {
                continue
            }
            let lastUsed = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
            found.append(FileResult(url: URL(fileURLWithPath: path), lastUsed: lastUsed, home: home))
        }
        return found
    }

    private func stopRunning() {
        guard let search = running else { return }
        running = nil
        for (query, read) in zip(search.queries, search.read) where read != nil { MDQueryStop(query) }
        log.notice("mdquery.stop predicate=\(search.predicates, privacy: .public)")
    }
}
