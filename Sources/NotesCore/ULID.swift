import Foundation

/// 48-bit ms timestamp + 80 random bits, Crockford base32 (26 chars). Not monotonic within a millisecond.
public enum ULID {
    private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")

    public static func generate() -> String {
        let millis = UInt128(clock_gettime_nsec_np(CLOCK_REALTIME) / 1_000_000)
        let value = millis << 80 | UInt128.random(in: 0..<(1 << 80))
        return String((0..<26).map { alphabet[Int((value >> (125 - 5 * $0)) & 31)] })
    }

    /// Same acceptance as the Rust `ulid` crate's decoder: 26 base32 chars, case-insensitive.
    public static func isValid(_ id: String) -> Bool {
        id.utf8.count == 26 && id.uppercased().allSatisfy(alphabet.contains)
    }
}
