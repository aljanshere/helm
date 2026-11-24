/// How far each query of one file search has run, closest query first. Only the widest query runs at first, as one
/// query costs Spotlight least: four at once made a search with no match end about 40 ms later. Once the widest one
/// has handed over `cap` names, which Spotlight picks in no set order, it stops and the narrower ones start, so the
/// exact names and the names that start with the text still arrive.
public struct FileQueries: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case waiting
        /// How many of the query's rows have been read.
        case reading(Int)
        case ended
    }

    private var states: [State]
    private let cap: Int

    public init(count: Int, cap: Int) {
        states = Array(repeating: .waiting, count: max(0, count - 1)) + (count > 0 ? [.reading(0)] : [])
        self.cap = cap
    }

    public var isDone: Bool {
        states.allSatisfy { $0 == .ended }
    }

    public var running: [Int] {
        states.indices.filter { index in
            if case .reading = states[index] { return true }
            return false
        }
    }

    /// The rows of query `index` to read next while it holds `count`: at most `chunk` of them, and never one past
    /// the cap. A notification can hold 20,000 rows, and reading one row's path takes about 0.2 ms.
    public func next(_ index: Int, count: Int, chunk: Int) -> Range<Int>? {
        guard case .reading(let from) = states[index] else { return nil }
        let end = min(count, cap, from + min(chunk, cap))
        return from < end ? from..<end : nil
    }

    public mutating func read(_ index: Int, to end: Int) {
        guard case .reading = states[index] else { return }
        states[index] = .reading(end)
    }

    /// Ends query `index` once it has finished or read `cap` rows. A capped query also ends the wider ones after it,
    /// whose other rows would all rank below its own. Returns the queries to start and the running ones to stop.
    public mutating func settle(_ index: Int, finished: Bool) -> (start: [Int], stop: [Int]) {
        guard case .reading(let read) = states[index] else { return ([], []) }
        let capped = read >= cap
        guard capped || finished else { return ([], []) }
        let ending = capped ? Array(index..<states.count) : [index]
        let stop = ending.filter(running.contains)
        for index in ending { states[index] = .ended }
        let waiting = states.indices.filter { states[$0] == .waiting }
        guard index == states.count - 1 else { return ([], stop) }
        for narrower in waiting { states[narrower] = capped ? .reading(0) : .ended }
        return (capped ? waiting : [], stop)
    }
}
