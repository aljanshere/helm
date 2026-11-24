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
    private static let typoPause: TimeInterval = 0.1

    /// The queries of one search, the closest first.
    private struct Search {
        let ticket: Int
        let queries: [MDQuery]
        /// The `TypoMatch` query. It runs after the name queries end with few rows, so it never delays their rows.
        let typo: MDQuery?
        var typoStarted = false
        var states: FileQueries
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

    /// Runs the predicates, which list the closest names first, as `FileQueries` orders them, then `typo` when they
    /// listed fewer than `TypoMatch.fewRows` rows. `onRows` gets the rows found so far, in `FileMatches` order for
    /// `text`, each time new ones arrive, and with `isLast` once every query has finished or stopped. Spotlight finds
    /// the first names in a few milliseconds but needs up to a second to finish, so the rows show as they arrive.
    func start(
        _ predicates: [String], typo: String? = nil, text: String,
        onRows: @escaping @Sendable (FileMatches, _ isLast: Bool) -> Void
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
            // The typo query hands over thousands of names, which only a value list reads fast.
            let typoQuery = typo.flatMap {
                MDQueryCreate(kCFAllocatorDefault, $0 as CFString, [kMDItemFSName] as CFArray, nil)
            }
            guard queries.count == predicates.count, (typoQuery == nil) == (typo == nil) else {
                log.reportError("mdquery.create failed created=\(queries.count) of=\(predicates.count)")
                return onRows(matches, true)
            }
            let search = Search(
                ticket: ticket, queries: queries, typo: typoQuery,
                states: FileQueries(count: queries.count, cap: Self.maxCount),
                matches: matches, predicates: joined, onRows: onRows
            )
            running = search
            log.notice("mdquery.start predicate=\(joined, privacy: .public)")
            execute([queries.count - 1], of: search)
        }
    }

    /// On `queue`: starts the queries at `indices`. A query that fails to start ends the search.
    private func execute(_ indices: [Int], of search: Search) {
        for index in indices {
            let query = search.queries[index]
            // By default a query hands over nothing for 200 ms, which is all of most searches.
            var batching = MDQueryGetBatchingParameters(query)
            (batching.first_max_num, batching.first_max_ms) = (RootSearch.fileLimit, 10)
            (batching.progress_max_num, batching.progress_max_ms) = (Self.maxCount, 100)
            MDQuerySetBatchingParameters(query, batching)
            MDQuerySetSearchScope(query, [home.path, "/Applications"] as CFArray, 0)
            MDQuerySetDispatchQueue(query, queue)
            guard MDQueryExecute(query, 0) else {
                log.reportError("mdquery.execute failed queries=\(search.queries.count)")
                stopRunning()
                return search.onRows(search.matches, true)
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

    /// On `queue`: adds the rows the query found since its last notification, up to the cap, then stops and starts
    /// queries as `FileQueries` says.
    private func read(_ notified: AnyObject?, finished: Bool) {
        guard var search = running else { return }
        if let typo = search.typo, typo === notified {
            if finished { readTypos(typo, of: search) }
            return
        }
        // Once the typo query runs, the name queries have ended and only it may end the search.
        guard !search.typoStarted, let index = search.queries.firstIndex(where: { $0 === notified }) else { return }
        let query = search.queries[index]
        let count = MDQueryGetResultCount(query)
        var grew = false
        // A search's first rows show after as many reads as root search shows, before the rest of the batch is read.
        while let rows = search.states.next(
            index, count: count, chunk: search.matches.rows.isEmpty ? RootSearch.fileLimit : Self.maxCount
        ) {
            if grew { search.onRows(search.matches, false) }
            let found = results(of: query, at: rows, ticket: search.ticket)
            // The read gave up for a replaced search. Its `stopRunning` waits on `queue` and stops the queries.
            guard isWanted(search.ticket) else { return }
            search.states.read(index, to: rows.upperBound)
            grew = search.matches.add(found)
        }
        let (start, stop) = search.states.settle(index, finished: finished)
        stop.forEach { MDQueryStop(search.queries[$0]) }
        let namesDone = search.states.isDone
        let typo = search.typo.flatMap { namesDone && search.matches.rows.count < TypoMatch.fewRows ? $0 : nil }
        search.typoStarted = typo != nil
        let isLast = namesDone && typo == nil
        running = isLast ? nil : search
        if grew || namesDone { search.onRows(search.matches, isLast) }
        execute(start, of: search)
        if let typo { startTypo(typo, of: search) }
    }

    /// On `queue`: starts the typo query once typing pauses, and `readTypos` reads it once it has finished. A typo
    /// query for each keystroke scanned every name while the next keystroke's queries ran, and slowed their rows.
    private func startTypo(_ query: MDQuery, of search: Search) {
        queue.asyncAfter(deadline: .now() + Self.typoPause) { [self] in
            guard isWanted(search.ticket), running?.ticket == search.ticket else { return }
            executeTypo(query, of: search)
        }
    }

    private func executeTypo(_ query: MDQuery, of search: Search) {
        MDQuerySetSearchScope(query, [home.path, "/Applications"] as CFArray, 0)
        MDQuerySetDispatchQueue(query, queue)
        guard MDQueryExecute(query, 0) else {
            log.reportError("mdquery.execute failed typo")
            stopRunning()
            return search.onRows(search.matches, true)
        }
        log.notice("mdquery.typo start")
    }

    /// On `queue`: adds the names `TypoMatch.closest` keeps, and ends the search.
    private func readTypos(_ query: MDQuery, of search: Search) {
        var search = search
        let text = search.matches.text.trimmingCharacters(in: .whitespaces)
        let count = MDQueryGetResultCount(query)
        let names = (0..<count).lazy.map { index in
            MDQueryGetAttributeValueOfResultAtIndex(query, kMDItemFSName, index).map {
                Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String
            }
        }
        guard let kept = TypoMatch.closest(names, to: text, limit: Self.maxCount, while: { isWanted(search.ticket) })
        else {
            return log.notice("mdquery.typo stale names=\(count)")
        }
        let found = results(of: query, at: kept, ticket: search.ticket)
        guard isWanted(search.ticket) else { return }
        log.notice("mdquery.typo end names=\(count) kept=\(kept.count)")
        running = nil
        _ = search.matches.add(found)
        search.onRows(search.matches, true)
    }

    /// Stops early once `ticket` is no longer the wanted search, so a new search does not wait for this read.
    private func results(of query: MDQuery, at indices: some Sequence<Int>, ticket: Int) -> [FileResult] {
        var found: [FileResult] = []
        for index in indices {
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
        search.states.running.forEach { MDQueryStop(search.queries[$0]) }
        if search.typoStarted, let typo = search.typo { MDQueryStop(typo) }
        log.notice("mdquery.stop predicate=\(search.predicates, privacy: .public)")
    }
}
