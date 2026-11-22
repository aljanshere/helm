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
    let events = stride(from: 0, to: data.count, by: chunkSize).flatMap { start in
        parser.parse(data.subdata(in: start..<min(start + chunkSize, data.count)))
    }
    return events + parser.finish()
}

/// Every split point, plus one byte at a time, which cuts every multi-byte character. Each run is repeated with the
/// trailing newlines cut, as when a provider closes the stream right after its last line.
func expectSameEventsForEverySplit(_ parser: some StreamParser, _ data: Data, _ expected: [ChatEvent]) {
    var unterminated = data
    while unterminated.last == UInt8(ascii: "\n") { unterminated.removeLast() }
    for data in [data, unterminated] {
        #expect(parse(parser, data, chunkSize: data.count) == expected)
        #expect(parse(parser, data, chunkSize: 1) == expected)
        for split in 1..<data.count {
            var copy = parser
            let events = copy.parse(data.prefix(split)) + copy.parse(data.suffix(from: split)) + copy.finish()
            #expect(events == expected, "split at byte \(split)")
        }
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
            .textDelta("Half"), .failed(ReplyFailure(.providerError, "Overloaded", code: "overloaded_error"))
        ])
    }

    @Test func openAIReplyStreamsTextThenFinishesOnDone() {
        expectSameEventsForEverySplit(OpenAIStreamParser(), aiFixture("openai-reply.sse"), [
            .textDelta("Salam, dünya "), .textDelta("👋🏽 日本"), .finished
        ])
    }

    @Test func openAIErrorChunkFailsTheReply() {
        expectSameEventsForEverySplit(OpenAIStreamParser(), aiFixture("openai-error.sse"), [
            .textDelta("Half"), .failed(ReplyFailure(.providerError, "Rate limit reached", number: 429))
        ])
    }

    @Test func anthropicExtendedThinkingStreamsAsThinkingDeltas() {
        let stream = """
            data: {"type":"content_block_start","index":0,"content_block":{"type":"thinking","thinking":""}}
            data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"Hmm"}}
            data: {"type":"content_block_delta","index":0,"delta":{"type":"signature_delta","signature":"c2ln"}}
            data: {"type":"content_block_start","index":1,"content_block":{"type":"text","text":""}}
            data: {"type":"content_block_delta","index":1,"delta":{"type":"text_delta","text":"Hi"}}
            data: {"type":"message_stop"}

            """
        expectSameEventsForEverySplit(AnthropicStreamParser(), Data(stream.utf8), [
            .thinkingDelta(""), .thinkingDelta("Hmm"), .textDelta("Hi"), .finished
        ])
    }

    @Test func malformedDataLineFailsTheReply() {
        var anthropic = AnthropicStreamParser()
        var openAI = OpenAIStreamParser()
        let line = Data("data: {\"type\":\n\n".utf8)
        let message = "The provider sent a malformed stream line."
        #expect(anthropic.parse(line) == [.failed(ReplyFailure(.malformedLine, message, code: "anthropic"))])
        #expect(openAI.parse(line) == [.failed(ReplyFailure(.malformedLine, message, code: "openai"))])
    }

    @Test func aReportedCodeIsOneHelmKnowsOrOther() {
        #expect(ReplyFailure(.providerError, "", code: "overloaded_error").reportedCode == .overloaded)
        #expect(ReplyFailure(.providerError, "", code: "Canary7731").reportedCode == .other)
        #expect(ReplyFailure(.endedEarly, "").reportedCode == nil)
    }

    @Test func finishParsesALastLineWithNoNewlineOnce() {
        var parser = OpenAIStreamParser()
        #expect(parser.parse(Data("data: [DONE]".utf8)) == [])
        #expect(parser.finish() == [.finished])
        #expect(parser.finish() == [])
    }
}
