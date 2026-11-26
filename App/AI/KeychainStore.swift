import ErrorReports
import Foundation
import Security

/// The API keys of every provider, as one JSON object of provider id to key, in one generic password item with
/// service `<bundle identifier>` and account `ai`. No code path logs a key or writes it anywhere else.
struct KeychainStore {
    struct Failure: ReportableError, CustomStringConvertible {
        let status: OSStatus
        var description: String { SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)" }
        var reportedCause: ReportMessage { "OSStatus \(status)" }
    }

    /// A keychain call blocks until the user answers a SecurityAgent prompt, so every call runs here, one at a time,
    /// and never on the main thread.
    private static let queue = DispatchQueue(label: "com.aljan.helm.keychain", qos: .userInitiated)

    let service: String
    private let account = "ai"

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func key(for provider: String) async throws(Failure) -> String? {
        try await onQueue { () throws(Failure) in try keys()[provider] }
    }

    /// An empty key removes the provider's entry.
    func setKey(_ key: String, for provider: String) async throws(Failure) {
        try await onQueue { () throws(Failure) in try writeKey(key, for: provider) }
    }

    private func onQueue<T: Sendable>(
        _ body: @escaping @Sendable () throws(Failure) -> T
    ) async throws(Failure) -> T {
        let result = await withCheckedContinuation { continuation in
            Self.queue.async { continuation.resume(returning: Result(catching: body)) }
        }
        return try result.get()
    }

    private func keys() throws(Failure) -> [String: String] {
        var item: CFTypeRef?
        var search = query
        search[kSecReturnData as String] = true
        let status = SecItemCopyMatching(search as CFDictionary, &item)
        if status == errSecItemNotFound { return [:] }
        guard status == errSecSuccess, let data = item as? Data else { throw Failure(status: status) }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    private func writeKey(_ key: String, for provider: String) throws(Failure) {
        var all = try keys()
        all[provider] = key.isEmpty ? nil : key
        // Encoding a dictionary of strings cannot fail.
        let data = (try? JSONEncoder().encode(all)) ?? Data()
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        guard status == errSecItemNotFound else {
            guard status == errSecSuccess else { throw Failure(status: status) }
            return
        }
        var item = query
        item[kSecValueData as String] = data
        let added = SecItemAdd(item as CFDictionary, nil)
        guard added == errSecSuccess else { throw Failure(status: added) }
    }
}
