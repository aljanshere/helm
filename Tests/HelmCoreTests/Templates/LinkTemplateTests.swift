@testable import HelmCore
import Testing

struct LinkTemplateTests {
    @Test func everyPlaceholderParses() throws {
        let template = try LinkTemplate("x{clipboard}{date}{time}{datetime}{day}{uuid}{argument}y")
        #expect(template.parts == [
            .text("x"), .placeholder(.clipboard), .placeholder(.date), .placeholder(.time),
            .placeholder(.datetime), .placeholder(.day), .placeholder(.uuid), .placeholder(.argument(0)), .text("y")
        ])
        #expect(template.arguments == [LinkTemplate.Argument(name: nil, defaultValue: nil)])
    }

    @Test func namedArgumentsKeepTheirDefaultAndANameUsedTwiceIsOneArgument() throws {
        let template = try LinkTemplate(
            #"https://a.example/{argument name="q" default="helm"}?{argument name="page"}#{argument name="q"}"#
        )
        #expect(template.arguments == [
            LinkTemplate.Argument(name: "q", defaultValue: "helm"),
            LinkTemplate.Argument(name: "page", defaultValue: nil)
        ])
        #expect(template.arguments.map(\.isRequired) == [false, true])
        #expect(template.parts == [
            .text("https://a.example/"), .placeholder(.argument(0)), .text("?"), .placeholder(.argument(1)),
            .text("#"), .placeholder(.argument(0))
        ])
    }

    @Test func atMostThreeArgumentsAreAllowed() throws {
        #expect(try LinkTemplate("{argument}{argument}{argument}").arguments.count == 3)
        #expect(throws: LinkTemplate.ParseError.tooManyArguments) {
            try LinkTemplate("{argument}{argument}{argument}{argument}")
        }
    }

    @Test func anUnclosedBraceIsRejected() {
        #expect(throws: LinkTemplate.ParseError.unclosedBrace) { try LinkTemplate("https://a.example/{argument") }
    }

    @Test func aLinkThatDoesNotParseOpensAsLiteralText() {
        for raw in ["https://a.example/{argument", "https://a.example/{argument}{argument}{argument}{argument}"] {
            let template = LinkTemplate(lenient: raw)
            #expect(template.arguments.isEmpty)
            #expect(PlaceholderResolver(clipboard: nil).resolve(template, arguments: []) == raw)
        }
        #expect(LinkTemplate(lenient: "/tmp/{argument}").arguments.count == 1)
    }

    @Test func onlyALinkWithClipboardUsesTheClipboard() throws {
        #expect(try LinkTemplate("/tmp/{clipboard}.txt").usesClipboard)
        #expect(try !LinkTemplate("/tmp/{argument}.txt").usesClipboard)
    }

    @Test func bracesThatAreNoPlaceholderStayText() throws {
        #expect(try LinkTemplate("a{json}b").parts == [.text("a{json}b")])
    }

    @Test func aLinkStartingWithASlashOrTildeIsAPath() throws {
        #expect(try LinkTemplate("/tmp/{argument}.txt").isPath)
        #expect(try LinkTemplate("~/{argument}").isPath)
        #expect(try !LinkTemplate("file:///tmp/{argument}.txt").isPath)
    }
}
