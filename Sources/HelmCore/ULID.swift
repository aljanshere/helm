import Foundation

/// A ULID: 48 bits of milliseconds since 1970, then 80 random bits, in Crockford base 32.
func ulid(at date: Date) -> String {
    let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    let milliseconds = UInt64(date.timeIntervalSince1970 * 1000)
    let time = (0..<10).reversed().map { alphabet[Int(milliseconds >> UInt64($0 * 5) & 31)] }
    let random = (0..<16).map { _ in alphabet.randomElement() ?? "0" }
    return String(time + random)
}
