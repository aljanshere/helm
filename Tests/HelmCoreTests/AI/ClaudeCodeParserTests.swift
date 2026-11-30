import Foundation
import HelmCore
import Testing

struct ClaudeCodeParserTests {
    @Test func toolUseRunCapturesSessionTextAndToolRow() {
        expectSameEventsForEverySplit(ClaudeCodeStreamParser(), aiFixture("claude-code-tool-use.jsonl"), [
            .session(id: "9f2c1d4e-7a3b-4c5d-8e6f-0a1b2c3d4e5f"),
            .textDelta("Baxıram "),
            .toolUse(name: "Bash", input: #"{"command":"ls","description":"List files"}"#),
            .textDelta("🙂 bir fayl var."),
            .finished
        ])
    }

    @Test func thinkingStreamsAsDeltasAndASubagentsThinkingStaysOut() {
        expectSameEventsForEverySplit(ClaudeCodeStreamParser(), aiFixture("claude-code-thinking.jsonl"), [
            .session(id: "7e8f9a0b-1c2d-4e3f-8a9b-0c1d2e3f4a5b"),
            .thinkingDelta(""), .thinkingDelta("Fayllara "), .thinkingDelta("baxmalıyam 🤔"),
            .toolUse(name: "Bash", input: #"{"command":"ls"}"#),
            .thinkingDelta(""),
            .textDelta("Bir fayl: "), .textDelta("a.txt."),
            .finished
        ])
    }

    @Test func aMalformedLineFailsTheReplyAndBlankLinesAreSkipped() {
        var parser = ClaudeCodeStreamParser()
        #expect(parser.parse(Data("\n{\"type\":\n".utf8)) == [
            .failed(ReplyFailure(.malformedLine, "The provider sent a malformed stream line.", code: "claude-code"))
        ])
    }

    @Test func aSystemLineWithATextEventIsSkipped() {
        var parser = ClaudeCodeStreamParser()
        let line = #"{"type":"system","subtype":"ui_invalidate","event":"ui.render","prompts_screened":true,"#
            + #""uuid":"2d96dee4-7739-4d6e-9db5-0e7f7f0aef44","session_id":"28f86f64-a71c-4d3f-bb11-c849a4a6d38a"}"#
        #expect(parser.parse(Data((line + "\n").utf8)) == [])
        #expect(parser.parse(Data("{\"type\":\"stream_event\",\"event\":\"Selam, gizli mətn\"}\n".utf8)) == [
            .failed(ReplyFailure(.malformedLine, "The provider sent a malformed stream line.", code: "claude-code"))
        ])
    }

    @Test func aStreamEventLineWithoutAnEventIsMalformed() {
        var parser = ClaudeCodeStreamParser()
        #expect(parser.parse(Data("{\"type\":\"stream_event\"}\n".utf8)) == [
            .failed(ReplyFailure(.malformedLine, "The provider sent a malformed stream line.", code: "claude-code"))
        ])
    }

    @Test func errorResultFailsTheReply() {
        expectSameEventsForEverySplit(ClaudeCodeStreamParser(), aiFixture("claude-code-error.jsonl"), [
            .session(id: "0b1c2d3e-4f5a-4b6c-8d7e-9f0a1b2c3d4e"),
            .failed(ReplyFailure(.providerError, "API Error: 529 Overloaded", code: "error_during_execution"))
        ])
    }

    @Test func nonZeroExitFailsWithLastStderrLine() {
        let stderr = "Warning: something\nError: Invalid model name\n"
        #expect(ClaudeCodeStreamParser.exited(status: 1, stderr: stderr)
            == .failed(ReplyFailure(.processExit, "Error: Invalid model name", number: 1)))
        #expect(ClaudeCodeStreamParser.exited(status: 2, stderr: "")
            == .failed(ReplyFailure(.processExit, "claude exited with status 2", number: 2)))
        #expect(ClaudeCodeStreamParser.exited(status: 0, stderr: stderr) == nil)
    }

    @Test func secondMessageResumesTheSessionWithOnlyTheNewPrompt() throws {
        let provider = ClaudeCodeProvider(
            executable: URL(fileURLWithPath: "/usr/local/bin/claude"),
            workingDirectory: URL(fileURLWithPath: "/tmp")
        )
        let history = [
            ChatTurn(role: .user, text: "first"),
            ChatTurn(role: .assistant, text: "reply"),
            ChatTurn(role: .user, text: "-second")
        ]
        let invocation = provider.invocation(history: history, sessionID: "abc", instructions: "")
        guard case let .process(_, arguments, directory, input) = invocation else {
            Issue.record("Claude Code must run a process")
            return
        }
        #expect(arguments.contains("-p"))
        #expect(arguments.split(separator: "--output-format").last?.first == "stream-json")
        #expect(arguments.split(separator: "--resume").last?.first == "abc")
        #expect(!arguments.contains("-second"))
        #expect(input == Data("-second".utf8))
        #expect(directory.path == "/tmp")

        guard case let .process(_, firstArguments, _, _) = provider.invocation(
            history: [history[0]], sessionID: nil, instructions: ""
        ) else {
            Issue.record("Claude Code must run a process")
            return
        }
        #expect(!firstArguments.contains("--resume"))
    }

    @Test func subagentMessagesStayOutOfTheTranscript() {
        expectSameEventsForEverySplit(ClaudeCodeStreamParser(), aiFixture("claude-code-subagent.jsonl"), [
            .session(id: "5d6e7f80-1a2b-4c3d-9e8f-7a6b5c4d3e2f"),
            .toolUse(name: "Task", input: #"{"prompt":"count files"}"#),
            .textDelta("Üç fayl."),
            .finished
        ])
    }
}
