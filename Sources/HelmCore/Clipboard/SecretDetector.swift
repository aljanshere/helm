import Foundation

/// Finds text that looks like a credential: a key with a known fixed prefix, a private key block, a JWT, or a `.env`
/// line that sets a secret. Best effort: a secret with no known shape passes.
public enum SecretDetector {
    public enum Kind: String, CaseIterable, Sendable {
        case anthropicKey, openAIKey, githubToken, awsAccessKey, slackToken, stripeKey, googleAPIKey, privateKey, jwt
        case envSecret
    }

    /// Only the first 64 KB is read, so a 10 MB copy costs the same as a 64 KB one.
    public static let scanLimit = 64 * 1024

    private static let edge = "(?<![A-Za-z0-9_-])"
    private static let end = "(?![A-Za-z0-9_-])"

    // The `sk-` body must hold a digit, an upper-case and a lower-case letter, so a lower-case slug or CSS class
    // after "sk-" does not match. Each lookahead is bounded, so a match attempt costs at most a few hundred steps.
    private static let patterns: [(Kind, NSRegularExpression)] = [
        (.anthropicKey, "\(edge)sk-ant-[a-z0-9]+-[A-Za-z0-9_-]{32,}"),
        (.openAIKey, """
            \(edge)sk-(?=[A-Za-z0-9_-]{0,200}[0-9])(?=[A-Za-z0-9_-]{0,200}[A-Z])(?=[A-Za-z0-9_-]{0,200}[a-z])\
            [A-Za-z0-9_-]{32,}
            """),
        (.githubToken, "\(edge)(?:gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{60,})\(end)"),
        (.awsAccessKey, "(?<![A-Za-z0-9])(?:AKIA|ASIA)[A-Z0-9]{16}(?![A-Za-z0-9])"),
        (.slackToken, "\(edge)xox[abprs]-[A-Za-z0-9-]{10,}"),
        (.stripeKey, "\(edge)(?:sk|rk)_live_[A-Za-z0-9]{24,}"),
        (.googleAPIKey, "\(edge)AIza[A-Za-z0-9_-]{35}\(end)"),
        (.privateKey, "-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY-----"),
        (.jwt, "\(edge)(eyJ[A-Za-z0-9_-]+)\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+")
    ].map { kind, pattern in
        // swiftlint:disable:next force_try
        (kind, try! NSRegularExpression(pattern: pattern))
    }

    /// The kind of the first secret found in the text's first `scanLimit` bytes, or nil.
    public static func detect(_ text: String) -> Kind? {
        let cut = text.utf8.index(text.startIndex, offsetBy: scanLimit, limitedBy: text.endIndex) ?? text.endIndex
        let scanned = String(text[..<cut])
        let string = scanned as NSString
        let range = NSRange(location: 0, length: string.length)
        for (kind, regex) in patterns {
            if kind == .jwt {
                var found = false
                regex.enumerateMatches(in: scanned, range: range) { match, _, stop in
                    guard let match, isJWTHeader(string.substring(with: match.range(at: 1))) else { return }
                    found = true
                    stop.pointee = true
                }
                if found { return kind }
            } else if regex.firstMatch(in: scanned, range: range) != nil {
                return kind
            }
        }
        return scanned.split(whereSeparator: \.isNewline).contains(where: isEnvSecretLine) ? .envSecret : nil
    }

    private static let envSecretParts: Set<Substring> = ["SECRET", "TOKEN", "PASSWORD", "PASSWD", "APIKEY"]

    /// A `.env` line whose upper-case key has a whole secret `_` part and a non-empty value, so `MAX_TOKENS=4096`
    /// passes and `GITHUB_TOKEN=x` does not. String ops, not a regex: a repeated `_` group backtracks quadratically.
    private static func isEnvSecretLine(_ line: Substring) -> Bool {
        let isBlank: (Character) -> Bool = { $0 == " " || $0 == "\t" }
        var rest = line.drop(while: isBlank)
        if rest.hasPrefix("export"), let next = rest.dropFirst(6).first, isBlank(next) {
            rest = rest.dropFirst(6).drop(while: isBlank)
        }
        guard let equals = rest.firstIndex(of: "=") else { return false }
        var key = rest[..<equals]
        while let last = key.last, isBlank(last) { key.removeLast() }
        let parts = key.split(separator: "_", omittingEmptySubsequences: false)
        let isKeyName = parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isASCII && ($0.isUppercase || $0.isNumber) }
        }
        let hasSecretPart = parts.contains(where: envSecretParts.contains)
            || zip(parts, parts.dropFirst()).contains { $0 == "API" && $1 == "KEY" }
        guard isKeyName, hasSecretPart else { return false }
        var value = rest[rest.index(after: equals)...].drop(while: isBlank)
        if value.first == "\"" || value.first == "'" { value = value.dropFirst() }
        guard let first = value.first else { return false }
        return !(first.isWhitespace || first == "\"" || first == "'" || first == "#")
    }

    /// A JWT header is base64url JSON with an `alg` field.
    static func isJWTHeader(_ part: String) -> Bool {
        var base64 = part.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64),
              let header = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return header["alg"] is String
    }
}
