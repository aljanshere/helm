/// One read per key at a time: asking for a key while its read runs joins that read instead of starting another.
/// Translate reads the API key through it, so queries typed while a keychain prompt is open share the read that the
/// prompt answers, instead of each queuing a read that raises the prompt again.
@MainActor
public final class SharedReads<Key: Hashable & Sendable, Value: Sendable> {
    private var running: [Key: Task<Value, any Error>] = [:]

    public init() {}

    /// The read of `key` that runs now, or a new one that calls `body`. A caller's cancellation does not stop it,
    /// because other callers may wait on it.
    public func read(_ key: Key, with body: @escaping @Sendable () async throws -> Value) -> Task<Value, any Error> {
        if let task = running[key] { return task }
        let task = Task {
            defer { self.running[key] = nil }
            return try await body()
        }
        running[key] = task
        return task
    }
}
