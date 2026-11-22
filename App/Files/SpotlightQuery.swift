import CoreServices
import ErrorReports
import Foundation
import HelmCore
import os

/// Runs one `MDQuery` at a time on its own serial queue. Starting a query stops the running one, and Spotlight posts
/// the finish notification on the same queue, so a stopped query never reports.
final class SpotlightQuery: @unchecked Sendable {
    // shortcut: the 200 cap keeps any 200 of the week's used files, sort in the query once a week holds more.
    static let recentFilesPredicate = "kMDItemLastUsedDate >= $time.today(-7)"
    private static let maxCount = 200
    private static let finished = Notification.Name(kMDQueryDidFinishNotification as String)

    private let queue = DispatchQueue(label: "com.aljan.helm.spotlight", qos: .userInitiated)
    private let log = Logger(subsystem: "com.aljan.helm", category: "files")
    private let home = FileManager.default.homeDirectoryForCurrentUser
    /// Spotlight indexes the Trash, so a file moved there would come back as a row.
    private let trash = FileManager.default.homeDirectoryForCurrentUser.path + "/.Trash/"
    /// Read and written only on `queue`.
    private var running: (query: MDQuery, onFinish: @Sendable ([FileResult]) -> Void)?
    private var runningPredicate = ""
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: Self.finished, object: nil, queue: nil
        ) { [weak self] in self?.finish($0.object as AnyObject) }
    }

    deinit {
        observer.map(NotificationCenter.default.removeObserver)
    }

    func start(_ predicate: String, onFinish: @escaping @Sendable ([FileResult]) -> Void) {
        queue.async { [self] in
            stopRunning()
            guard let query = MDQueryCreate(kCFAllocatorDefault, predicate as CFString, nil, nil) else {
                log.reportError("mdquery.create failed predicate=\(predicate, privacy: .public)")
                onFinish([])
                return
            }
            MDQuerySetMaxCount(query, Self.maxCount)
            MDQuerySetSearchScope(query, [home.path, "/Applications"] as CFArray, 0)
            MDQuerySetDispatchQueue(query, queue)
            running = (query, onFinish)
            runningPredicate = predicate
            log.notice("mdquery.start predicate=\(predicate, privacy: .public)")
            guard MDQueryExecute(query, 0) else {
                log.reportError("mdquery.execute failed predicate=\(predicate, privacy: .public)")
                stopRunning()
                onFinish([])
                return
            }
        }
    }

    func stop() {
        queue.async { [self] in stopRunning() }
    }

    private func finish(_ finished: AnyObject?) {
        guard let (query, onFinish) = running, finished === query else { return }
        running = nil
        let results = (0..<MDQueryGetResultCount(query)).compactMap { index -> FileResult? in
            guard let raw = MDQueryGetResultAtIndex(query, index) else { return nil }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String, !path.hasPrefix(trash) else {
                return nil
            }
            let lastUsed = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
            return FileResult(url: URL(fileURLWithPath: path), lastUsed: lastUsed, home: home)
        }
        MDQueryStop(query)
        onFinish(results)
    }

    private func stopRunning() {
        guard let (query, _) = running else { return }
        running = nil
        MDQueryStop(query)
        log.notice("mdquery.stop predicate=\(self.runningPredicate, privacy: .public)")
    }
}
