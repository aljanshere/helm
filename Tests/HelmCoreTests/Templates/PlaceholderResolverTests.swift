import Foundation
import HelmCore
import Testing

struct PlaceholderResolverTests {
    private let resolver = PlaceholderResolver(
        clipboard: "beta", now: Date(timeIntervalSince1970: 1_800_000_000), locale: Locale(identifier: "en_US"),
        timeZone: TimeZone(identifier: "UTC") ?? .current,
        uuid: UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F") ?? UUID()
    )

    private func resolve(_ link: String, _ arguments: [String] = []) throws -> String {
        resolver.resolve(try LinkTemplate(link), arguments: arguments)
    }

    @Test func argumentValuesArePercentEncodedInAURL() throws {
        #expect(try resolve("https://www.google.com/search?q={argument}", ["a b&c"])
            == "https://www.google.com/search?q=a%20b%26c")
        #expect(try resolve("file:///tmp/helm-verify/{argument}.txt", ["a b"]) == "file:///tmp/helm-verify/a%20b.txt")
    }

    @Test func aPathGetsTheValueAsTyped() throws {
        #expect(try resolve("/tmp/helm-verify/{argument}.txt", ["a b&c"]) == "/tmp/helm-verify/a b&c.txt")
    }

    @Test func clipboardFillsItsPlaceholder() throws {
        #expect(try resolve("file:///tmp/helm-verify/{clipboard}.txt") == "file:///tmp/helm-verify/beta.txt")
        let empty = PlaceholderResolver(clipboard: nil)
        #expect(empty.resolve(try LinkTemplate("/tmp/{clipboard}x"), arguments: []) == "/tmp/x")
    }

    @Test func anEmptyArgumentTakesItsDefault() throws {
        let link = #"/s/{argument name="q" default="helm"}/{argument name="q"}"#
        #expect(try resolve(link, [""]) == "/s/helm/helm")
        #expect(try resolve(link, ["x"]) == "/s/x/x")
    }

    @Test func dateTimeDayAndUUIDUseTheGivenClockAndLocale() throws {
        #expect(try resolve("/{date}|{time}|{datetime}|{day}")
            == "/Jan 15, 2027|8:00\u{202F}AM|Jan 15, 2027 at 8:00\u{202F}AM|Friday")
        #expect(try resolve("/{uuid}") == "/E621E1F8-C36C-495A-93FC-0C247A3E6E5F")
    }
}
