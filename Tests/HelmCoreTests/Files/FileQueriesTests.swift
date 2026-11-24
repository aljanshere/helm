import HelmCore
import Testing

struct FileQueriesTests {
    @Test func onlyTheWidestQueryRunsAtFirst() {
        #expect(FileQueries(count: 4, cap: 200).running == [3])
    }

    @Test func aBatchOfManyRowsIsReadOnlyUpToTheCap() {
        var queries = FileQueries(count: 4, cap: 200)
        #expect(queries.next(3, count: 20000, chunk: 8) == 0..<8)
        queries.read(3, to: 8)
        #expect(queries.next(3, count: 20000, chunk: 200) == 8..<200)
        queries.read(3, to: 200)
        #expect(queries.next(3, count: 20000, chunk: 200) == nil)
        #expect(queries.next(3, count: 20000, chunk: .max) == nil)
    }

    @Test func aCappedWidestQueryStopsAndStartsTheNarrowerOnes() {
        var queries = FileQueries(count: 4, cap: 200)
        queries.read(3, to: 200)
        let settled = queries.settle(3, finished: false)
        #expect(settled.start == [0, 1, 2])
        #expect(settled.stop == [3])
        #expect(queries.running == [0, 1, 2])
        #expect(queries.next(1, count: 5000, chunk: 200) == 0..<200)
    }

    @Test func aWidestQueryThatFinishesUnderTheCapEndsTheSearch() {
        var queries = FileQueries(count: 4, cap: 200)
        queries.read(3, to: 12)
        let running = queries.settle(3, finished: false)
        #expect(running.start.isEmpty && running.stop.isEmpty && !queries.isDone)
        let finished = queries.settle(3, finished: true)
        #expect(finished.start.isEmpty)
        #expect(finished.stop == [3])
        #expect(queries.isDone)
    }

    @Test func aCappedNarrowerQueryStopsTheWiderOnes() {
        var queries = FileQueries(count: 4, cap: 200)
        queries.read(3, to: 200)
        _ = queries.settle(3, finished: false)
        queries.read(1, to: 200)
        #expect(queries.settle(1, finished: false).stop == [1, 2])
        #expect(queries.running == [0])
        _ = queries.settle(0, finished: true)
        #expect(queries.isDone)
    }
}
