import Foundation
import HelmCore
import Testing

/// Fixtures are read from the source tree so the test target needs no extra resource entry.
func aiFixture(_ name: String, filePath: String = #filePath) -> Data {
    let url = URL(fileURLWithPath: filePath).deletingLastPathComponent().appending(path: "Fixtures/\(name)")
    guard let data = try? Data(contentsOf: url) else { preconditionFailure("Missing AI fixture \(name)") }
    return data
}

func parse(_ parser: some StreamParser, _ data: Data, chunkSize: Int) -> [ChatEvent] {
    var parser = parser
    return stride(from: 0, to: data.count, by: chunkSize).flatMap { start in
        parser.parse(data.subdata(in: start..<min(start + chunkSize, data.count)))
    }
}

/// Every split point, plus one byte at a time, which cuts every multi-byte character.
func expectSameEventsForEverySplit(_ parser: some StreamParser, _ data: Data, _ expected: [ChatEvent]) {
    #expect(parse(parser, data, chunkSize: data.count) == expected)
    #expect(parse(parser, data, chunkSize: 1) == expected)
    for split in 1..<data.count {
        var copy = parser
        let events = copy.parse(data.prefix(split)) + copy.parse(data.suffix(from: split))
        #expect(events == expected, "split at byte \(split)")
    }
}

struct StreamParserTests {
    @Test func anthropicReplyStreamsTextThenFinishes() {
        expectSameEventsForEverySplit(AnthropicStreamParser(), aiFixture("anthropic-reply.sse"), [
            .textDelta("Salam, dünya "), .textDelta("👋🏽 日本"), .finished
        ])
    }

    @Test func anthropicErrorEventFailsTheReply() {
        expectSameEventsForEverySplit(AnthropicStreamParser(), aiFixture("anthropic-error.sse"), [
            .textDelta("Half"), .failed("Overloaded")
        ])
    }

    @Test func openAIReplyStreamsTextThenFinishesOnDone() {
        expectSameEventsForEverySplit(OpenAIStreamParser(), aiFixture("openai-reply.sse"), [
            .textDelta("Salam, dünya "), .textDelta("👋🏽 日本"), .finished
        ])
    }

    @Test func openAIErrorChunkFailsTheReply() {
        expectSameEventsForEverySplit(OpenAIStreamParser(), aiFixture("openai-error.sse"), [
            .textDelta("Half"), .failed("Rate limit reached")
        ])
    }

    @Test func malformedDataLineFailsTheReply() {
        var anthropic = AnthropicStreamParser()
        var openAI = OpenAIStreamParser()
        let line = Data("data: {\"type\":\n\n".utf8)
        #expect(anthropic.parse(line) == [.failed("The provider sent a malformed stream line.")])
        #expect(openAI.parse(line) == [.failed("The provider sent a malformed stream line.")])
    }
}
