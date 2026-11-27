import HelmCore
import Testing

@MainActor
struct SharedReadsTests {
    private actor Counter {
        private(set) var value = 0
        func add() { value += 1 }
    }

    private struct Denied: Error {}

    @Test func joinsTheRunningReadOfTheSameKey() async throws {
        let reads = SharedReads<String, String?>()
        let count = Counter()
        let body: @Sendable () async throws -> String? = {
            await count.add()
            return "key"
        }
        let replaced = reads.read("stub", with: body)
        let latest = reads.read("stub", with: body)
        #expect(try await replaced.value == "key")
        #expect(try await latest.value == "key")
        #expect(await count.value == 1)
    }

    @Test func readsAgainOnceTheReadEndedAndReadsEachKeyOnItsOwn() async throws {
        let reads = SharedReads<String, String?>()
        let count = Counter()
        let body: @Sendable () async throws -> String? = {
            await count.add()
            return "key"
        }
        _ = try await reads.read("stub", with: body).value
        _ = try await reads.read("stub", with: body).value
        _ = try await reads.read("other", with: body).value
        #expect(await count.value == 3)
    }

    @Test func everyCallerOfASharedReadGetsItsFailure() async {
        let reads = SharedReads<String, String?>()
        let body: @Sendable () async throws -> String? = { throw Denied() }
        let replaced = reads.read("stub", with: body)
        let latest = reads.read("stub", with: body)
        await #expect(throws: Denied.self) { try await replaced.value }
        await #expect(throws: Denied.self) { try await latest.value }
    }
}
