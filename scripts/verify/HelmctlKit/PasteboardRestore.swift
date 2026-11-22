import CryptoKit
import Foundation

/// What teardown does with the board the lane saved. It puts the save back only while the board still holds the
/// lane's own last write, so a copy anyone else made during the lane (the Mac's owner, or Helm) stays.
public enum PasteboardRestore: String, Sendable {
    case unchanged
    case restored
    case keptOwnerCopy = "kept-owner-copy"

    /// The board right after a lane's write: its change count and the digest of its content.
    public struct Write: Equatable, Sendable {
        public let changeCount: Int
        public let digest: String

        public init(changeCount: Int, digest: String) {
            self.changeCount = changeCount
            self.digest = digest
        }
    }

    /// `digest` reads the whole board, so it runs only when the change counts already match the lane's write.
    public static func decide(
        savedChangeCount: Int, lastWrite: Write?, changeCount: Int, digest: () -> String
    ) -> PasteboardRestore {
        if changeCount == savedChangeCount { return .unchanged }
        guard let lastWrite, lastWrite.changeCount == changeCount, lastWrite.digest == digest() else {
            return .keptOwnerCopy
        }
        return .restored
    }

    /// SHA-256 over every item's types and data in order, each part prefixed with its length, so no two boards that
    /// split the same bytes differently share a digest.
    public static func digest(_ items: [[(type: String, data: Data)]]) -> String {
        var hasher = SHA256()
        func length(_ count: Int) {
            withUnsafeBytes(of: UInt64(count).littleEndian) { hasher.update(bufferPointer: $0) }
        }
        for item in items {
            length(item.count)
            for (type, data) in item {
                for part in [Data(type.utf8), data] {
                    length(part.count)
                    hasher.update(data: part)
                }
            }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
