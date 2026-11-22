import CoreServices
import ErrorReports
import Foundation
import HelmCore
import os

/// Runs one search at a time on its own serial queue. Starting a search stops the running one, and Spotlight posts
/// the finish notification on the same queue, so a stopped search never reports.
final class SpotlightQuery: @unchecked Sendable {
    // shortcut: the 200 cap keeps any 200 of the week's used files, sort in the query once a week holds more.
    static let recentFilesPredicate = "kMDItemLastUsedDate >= $time.today(-7)"
    private static let maxCount = 200
    private static let finished = Notification.Name(kMDQueryDidFinishNotification as String)

    /// Queries that run at once; each one's results wait in `found` until all have finished.
    private struct Search {
        let queries: [MDQuery]
        var found: [[FileResult]?]
        var capped = false
        let predicates: String
        let then: ([[FileResult]], Bool) -> Void
    }

    private let queue = DispatchQueue(label: "com.aljan.helm.spotlight", qos: .userInitiated)
    private let log = Logger(subsystem: "com.aljan.helm", category: "files")
    private let home = FileManager.default.homeDirectoryForCurrentUser
    /// Spotlight indexes the Trash, so a file moved there would come back as a row.
    private let trash = FileManager.default.homeDirectoryForCurrentUser.path + "/.Trash/"
    /// Read and written only on `queue`.
    private var running: Search?
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: Self.finished, object: nil, queue: nil
        ) { [weak self] in self?.finish($0.object as AnyObject) }
    }

    deinit {
        observer.map(NotificationCenter.default.removeObserver)
    }

    /// Runs the last, broadest predicate. Only when it reaches the cap, which drops matches in no set order, do the
    /// narrower ones run, at once, and their results come first, with no path twice, up to the cap. Every query adds
    /// Spotlight work while the user types, so the narrower ones never run for a query that fits under the cap.
    func start(_ predicates: [String], onFinish: @escaping @Sendable ([FileResult]) -> Void) {
        queue.async { [self] in
            stopRunning()
            guard let broadest = predicates.last else { return onFinish([]) }
            run([broadest]) { [self] found, capped in
                guard capped, predicates.count > 1 else { return onFinish(found.first ?? []) }
                run(Array(predicates.dropLast())) { narrower, _ in
                    var seen = Set<URL>()
                    let merged = (narrower + found).joined().filter { seen.insert($0.url).inserted }
                    onFinish(Array(merged.prefix(Self.maxCount)))
                }
            }
        }
    }

    /// On `queue`: runs the predicates at once, then hands over each one's results in order, and whether any reached
    /// the cap.
    private func run(_ predicates: [String], then: @escaping ([[FileResult]], Bool) -> Void) {
        let joined = predicates.joined(separator: " ; ")
        let queries = predicates.compactMap { MDQueryCreate(kCFAllocatorDefault, $0 as CFString, nil, nil) }
        guard queries.count == predicates.count else {
            log.reportError("mdquery.create failed created=\(queries.count) of=\(predicates.count)")
            return then([], false)
        }
        running = Search(queries: queries, found: queries.map { _ in nil }, predicates: joined, then: then)
        log.notice("mdquery.start predicate=\(joined, privacy: .public)")
        for query in queries {
            MDQuerySetMaxCount(query, Self.maxCount)
            MDQuerySetSearchScope(query, [home.path, "/Applications"] as CFArray, 0)
            MDQuerySetDispatchQueue(query, queue)
            guard MDQueryExecute(query, 0) else {
                log.reportError("mdquery.execute failed queries=\(queries.count)")
                stopRunning()
                return then([], false)
            }
        }
    }

    func stop() {
        queue.async { [self] in stopRunning() }
    }

    private func finish(_ finished: AnyObject?) {
        guard var search = running, let index = search.queries.firstIndex(where: { $0 === finished }) else { return }
        let query = search.queries[index]
        search.found[index] = results(of: query)
        search.capped = search.capped || MDQueryGetResultCount(query) >= Self.maxCount
        MDQueryStop(query)
        running = search
        guard search.found.allSatisfy({ $0 != nil }) else { return }
        running = nil
        search.then(search.found.compactMap { $0 }, search.capped)
    }

    private func results(of query: MDQuery) -> [FileResult] {
        (0..<MDQueryGetResultCount(query)).compactMap { index -> FileResult? in
            guard let raw = MDQueryGetResultAtIndex(query, index) else { return nil }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String, !path.hasPrefix(trash) else {
                return nil
            }
            let lastUsed = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
            return FileResult(url: URL(fileURLWithPath: path), lastUsed: lastUsed, home: home)
        }
    }

    private func stopRunning() {
        guard let search = running else { return }
        running = nil
        search.queries.forEach(MDQueryStop)
        log.notice("mdquery.stop predicate=\(search.predicates, privacy: .public)")
    }
}
