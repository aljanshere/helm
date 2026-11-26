/// Which Translate card query translates, and when. One translation runs at a time, and once it lands the newest query
/// starts, so fast typing never queues stale ones. A query starts only when it changes, so a failed translation is not
/// retried until the query changes.
public struct TranslationQueue: Sendable {
    public struct Job: Equatable, Sendable {
        public let ticket: Int
        public let query: TranslateQuery
    }

    public enum Landing: Equatable, Sendable {
        /// A newer query cancelled the job, so its outcome is dropped.
        case replaced
        /// The job's outcome stands, and `next` is the newest query's job, if one waits.
        case landed(next: Job?)
    }

    private var latest: TranslateQuery?
    private var running: Job?
    private var runningWaitsForAI = false
    private var tickets = 0

    public init() {}

    /// The query of the card root search shows now. `cancel` is true when the running job only waited for a typing
    /// pause, so the caller stops it; `start` is the job to run.
    public mutating func want(
        _ query: TranslateQuery?, known: (TranslateQuery) -> TranslationOutcome?
    ) -> (cancel: Bool, start: Job?) {
        guard query != latest else { return (false, nil) }
        latest = query
        let cancel = runningWaitsForAI
        if cancel {
            running = nil
            runningWaitsForAI = false
        }
        return (cancel, startNewest(known: known))
    }

    /// Called before an AI translation's typing pause; false when a newer query replaced the job already.
    public mutating func waitForAI(_ job: Job) -> Bool {
        guard running == job, latest == job.query else { return false }
        runningWaitsForAI = true
        return true
    }

    public mutating func land(_ job: Job, known: (TranslateQuery) -> TranslationOutcome?) -> Landing {
        guard running == job else { return .replaced }
        running = nil
        runningWaitsForAI = false
        return .landed(next: latest == job.query ? nil : startNewest(known: known))
    }

    /// A query with an outcome other than a failure needs no translation.
    private mutating func startNewest(known: (TranslateQuery) -> TranslationOutcome?) -> Job? {
        guard running == nil, let query = latest else { return nil }
        if let outcome = known(query) {
            guard case .failed = outcome else { return nil }
        }
        tickets += 1
        let job = Job(ticket: tickets, query: query)
        running = job
        return job
    }
}
