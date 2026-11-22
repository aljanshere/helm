import CoreServices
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

    /// One search: its queries run at once, and each one's results wait in `found` until all have finished.
    private struct Search {
        let queries: [MDQuery]
        var found: [[FileResult]?]
        let predicates: String
        let onFinish: @Sendable ([FileResult]) -> Void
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

    /// Runs every predicate and reports their results in the predicates' order, with no path twice, up to the cap.
    func start(_ predicates: [String], onFinish: @escaping @Sendable ([FileResult]) -> Void) {
        queue.async { [self] in
            stopRunning()
            let joined = predicates.joined(separator: " ; ")
            let queries = predicates.compactMap { MDQueryCreate(kCFAllocatorDefault, $0 as CFString, nil, nil) }
            guard queries.count == predicates.count else {
                log.error("mdquery.create failed predicate=\(joined, privacy: .public)")
                onFinish([])
                return
            }
            running = Search(queries: queries, found: queries.map { _ in nil }, predicates: joined, onFinish: onFinish)
            log.notice("mdquery.start predicate=\(joined, privacy: .public)")
            for query in queries {
                MDQuerySetMaxCount(query, Self.maxCount)
                MDQuerySetSearchScope(query, [home.path, "/Applications"] as CFArray, 0)
                MDQuerySetDispatchQueue(query, queue)
                guard MDQueryExecute(query, 0) else {
                    log.error("mdquery.execute failed predicate=\(joined, privacy: .public)")
                    stopRunning()
                    onFinish([])
                    return
                }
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
        MDQueryStop(query)
        running = search
        guard search.found.allSatisfy({ $0 != nil }) else { return }
        running = nil
        var seen = Set<URL>()
        let merged = search.found.compactMap { $0 }.joined().filter { seen.insert($0.url).inserted }
        search.onFinish(Array(merged.prefix(Self.maxCount)))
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
