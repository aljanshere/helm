import Foundation
import Testing
@testable import HelmCore

/// Every fake key is built from parts at run time, so no literal in this file has a real key's shape.
/// Serialized because parallel cases queue on the shared regexes, which would break the cost test's time bound.
@Suite(.serialized)
struct SecretDetectorTests {
    private static func body(_ count: Int) -> String {
        String(String(repeating: "aZ3kQ9xW7mB2", count: count / 12 + 1).prefix(count))
    }

    private static func base64URL(_ json: String) -> String {
        Data(json.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static let jwt = [
        base64URL(#"{"alg":"HS256","typ":"JWT"}"#), base64URL(#"{"sub":"1234567890","name":"Fake"}"#), body(43)
    ].joined(separator: ".")

    static let secrets: [(String, SecretDetector.Kind)] = [
        (["sk", "ant", "api03", body(93)].joined(separator: "-"), .anthropicKey),
        (["sk", "proj", body(48)].joined(separator: "-"), .openAIKey),
        (["sk", "proj", body(30), body(20) + "_" + body(40)].joined(separator: "-"), .openAIKey),
        ("sk-" + body(48), .openAIKey),
        ("gh" + "p_" + body(36), .githubToken),
        ("gh" + "o_" + body(36), .githubToken),
        ("gh" + "u_" + body(36), .githubToken),
        ("gh" + "s_" + body(36), .githubToken),
        ("gh" + "r_" + body(36), .githubToken),
        ("github" + "_pat_" + body(22) + "_" + body(59), .githubToken),
        ("AK" + "IA" + "QX7ZJ4K2M9B3T6WP", .awsAccessKey),
        ("AS" + "IA" + "QX7ZJ4K2M9B3T6WP", .awsAccessKey),
        ("xo" + "xb-" + "123456789012-1234567890123-" + body(24), .slackToken),
        ("xo" + "xp-" + body(40), .slackToken),
        ("sk" + "_live_" + body(24), .stripeKey),
        ("rk" + "_live_" + body(24), .stripeKey),
        ("AI" + "za" + body(35), .googleAPIKey),
        ("-----BEGIN " + "RSA PRIVATE KEY-----\nMIIEpAIBAAKCAQEA" + body(64) + "\n-----END RSA PRIVATE KEY-----",
         .privateKey),
        ("-----BEGIN " + "OPENSSH PRIVATE KEY-----\nb3BlbnNzaC1rZXktdjEAAAAA" + body(64), .privateKey),
        ("-----BEGIN " + "PRIVATE KEY-----\nMIIEvQIBADANBgkqhkiG9w0BAQEFAASC" + body(64), .privateKey),
        (jwt, .jwt),
        ("Authorization: Bearer " + jwt, .jwt),
        ("OPENAI_API_KEY=" + body(20), .envSecret),
        ("export GITHUB_TOKEN=\"" + body(20) + "\"", .envSecret),
        ("DB_PASSWORD=hunter2", .envSecret),
        ("AWS_SECRET_ACCESS_KEY = " + body(40), .envSecret),
        ("  CLIENT_SECRET='" + body(16) + "'", .envSecret)
    ]

    @Test(arguments: secrets)
    func findsASecretCopiedOnItsOwn(_ text: String, _ kind: SecretDetector.Kind) {
        #expect(SecretDetector.detect(text) == kind)
    }

    @Test(arguments: secrets)
    func findsASecretInsideALongLog(_ text: String, _ kind: SecretDetector.Kind) {
        let lines = (0..<200).map { "2026-11-19 10:00:\($0 % 60) INFO request \($0) served in 12 ms" }
        let log = (lines[..<120] + [text] + lines[120...]).joined(separator: "\n")
        #expect(SecretDetector.detect(log) == kind)
    }

    static let nearMisses: [String] = [
        "Ask-driven task-based tooling for sk-learn users, with risk-free desk-side help.",
        "sk-" + "this-is-a-very-long-kebab-case-identifier-name-without-digits",
        "2c64927e8a1f0b3d5c7e9f1a2b4c6d8e0f1a3b5c",
        "commit 2c64927e8a1f0b3d5c7e9f1a2b4c6d8e0f1a3b5c\nAuthor: A <a@example.com>",
        "3F2504E0-4F89-11D3-9A0C-0305E82C3301",
        "https://example.com/reset?token=abc123&page=2",
        "https://example.com/search?q=api_key&key=short",
        "Pass password=<value> to the CLI, or set the password= option in the config file.",
        "Set API_KEY in your shell before you run the script.",
        "MAX_TOKENS=4096\nTOKENIZER=cl100k",
        "PASSWORD=\nAPI_KEY=\"\"\nSECRET_KEY=   ",
        "AKIAEXAMPLE is too short to be a key.",
        "ghp_ followed by nothing",
        "a.b.c and v1.2.3 and file.tar.gz",
        [base64URL(#"{"typ":"JWT"}"#), base64URL(#"{"sub":"1"}"#), "c2ln"].joined(separator: "."),
        "The -----BEGIN CERTIFICATE----- block is public.",
        "Hello, world. This is a normal sentence about secrets, tokens and passwords.",
        "https://blog.example.com/posts/" + "sk-" + "2024-review-of-the-best-mechanical-keyboards",
        "." + "sk-" + "button-primary-2xl-rounded-shadow-hover { color: red }",
        "let flag = \"" + "sk-" + "checkout-v2-rollout-2026-eu-west-canary\""
    ]

    @Test(arguments: nearMisses)
    func passesTextThatOnlyLooksClose(_ text: String) {
        #expect(SecretDetector.detect(text) == nil)
    }

    /// Known gaps: these hold a secret but have no shape the detector knows, so they are stored by design.
    static let storedByDesign: [String] = [
        "export KEY=" + body(40),
        "{\"api_key\": \"" + body(40) + "\"}",
        "token: " + body(40),
        "openai_api_key=" + body(40),
        "Authorization: Bearer " + body(40),
        String(["sk", "proj", body(48)].joined(separator: "-").prefix(20)) + "\n"
            + String(["sk", "proj", body(48)].joined(separator: "-").dropFirst(20)),
        "-----BEGIN PGP " + "PRIVATE KEY BLOCK-----\n" + body(60),
        "gl" + "pat-" + body(20)
    ]

    @Test(arguments: storedByDesign)
    func storesSecretsWithNoKnownShape(_ text: String) {
        #expect(SecretDetector.detect(text) == nil)
    }

    private static func fill(_ unit: String) -> String {
        String(String(repeating: unit, count: SecretDetector.scanLimit / unit.utf8.count + 1)
            .utf8.prefix(SecretDetector.scanLimit))!
    }

    /// 64 KB of repeated near-matches per pattern. A backtracking pattern takes seconds here; a linear one under 30 ms
    /// in a debug build.
    static let adversarial: [String] = [
        fill(" sk-ant-a"), "sk-ant-" + String(repeating: "a", count: SecretDetector.scanLimit),
        fill(" sk-" + String(repeating: "a", count: 210)), fill(" sk-" + body(31) + "-"),
        fill(" gh" + "p_" + String(repeating: "a", count: 35)), "github" + "_pat_" + fill("a_"),
        fill(" AK" + "IA" + String(repeating: "A", count: 15)),
        fill(" xo" + "xb-"), fill(" sk" + "_live_" + String(repeating: "a", count: 23)),
        fill(" AI" + "za" + String(repeating: "a", count: 34)),
        fill("-----BEGIN A B C D E F "), "-----BEGIN " + fill("AB "),
        fill("eyJa."), fill("eyJa.b.c "),
        fill("TOKEN_"), fill(String(repeating: "TOKEN_", count: 200) + "X\n"), fill("A_"), fill("export \t")
    ]

    @Test(arguments: adversarial)
    func everyPatternStaysFastOnAdversarialInput(_ text: String) {
        let clock = ContinuousClock()
        let fastest = (0..<3).map { _ in clock.measure { _ = SecretDetector.detect(text) } }.min()!
        #expect(fastest < .milliseconds(100))
    }

    @Test func passesABase64Image() {
        var state: UInt32 = 1
        let bytes = Data((0..<60_000).map { _ in
            state = state &* 1_664_525 &+ 1_013_904_223
            return UInt8(state >> 24)
        })
        #expect(SecretDetector.detect("data:image/png;base64," + bytes.base64EncodedString()) == nil)
    }

    @Test func readsOnlyTheFirst64KB() {
        let filler = String(repeating: "x", count: SecretDetector.scanLimit)
        #expect(SecretDetector.detect(filler + "\n" + Self.secrets[0].0) == nil)
        #expect(SecretDetector.detect(Self.secrets[0].0 + "\n" + filler) == .anthropicKey)
    }

    @Test func theClassifierSkipsASecretOnlyWhenAsked() throws {
        let key = Self.secrets[1].0
        let copy = ClipboardCopy(
            representations: [ClipboardRepresentation(uti: ClipboardType.plainText, data: Data(key.utf8))],
            sourceBundleID: "com.apple.TextEdit"
        )
        #expect(throws: ClipboardSkip.secret) { try ClipboardClassifier.classify(copy, skipSecrets: true).get() }
        #expect(try ClipboardClassifier.classify(copy, skipSecrets: false).get().text == key)
    }

    @Test func skippingSecretsIsOnByDefault() {
        #expect(SettingKey<Bool>.clipboardSkipSecrets.defaultValue)
        #expect(SettingKey<Bool>.clipboardSkipSecrets.parse("false") == false)
    }
}
