// A local stand-in for the Anthropic Messages API and OpenAI-compatible chat completions, so verify lanes never
// spend money. Build with `swiftc -O -o /tmp/helm-verify/bin/ai-stub scripts/verify/ai-stub.swift`.
// Usage: ai-stub [--port 8765] [--chunks 3] [--delay-ms 0] [--fail 0] [--reply <text>] [--key <expected key>]
// --fail <n> answers the first n requests with HTTP 500. Each request and each chunk is logged to stdout with the
// uptime it was sent at; the key is only compared, never printed.
import Foundation
import Network

struct Config {
    var port: UInt16 = 8765
    var chunks = 3
    var delay = 0.0
    var failures = 0
    var reply = "Stub reply from Helm."
    var key: String?

    init(_ arguments: [String]) {
        var rest = arguments[...]
        func value() -> String {
            guard let value = rest.popFirst() else { fatalError("a flag needs a value") }
            return value
        }
        while let flag = rest.popFirst() {
            switch flag {
            case "--port": port = UInt16(value()) ?? port
            case "--chunks": chunks = max(1, Int(value()) ?? chunks)
            case "--delay-ms": delay = (Double(value()) ?? 0) / 1000
            case "--fail": failures = Int(value()) ?? 0
            case "--reply": reply = value()
            case "--key": key = value()
            default: fatalError("unknown flag \(flag)")
            }
        }
    }
}

let config = Config(Array(CommandLine.arguments.dropFirst()))
let queue = DispatchQueue(label: "ai-stub")
var requests = 0

func log(_ line: String) {
    print("\(line) uptime_ms=\(Int(ProcessInfo.processInfo.systemUptime * 1000))")
    fflush(stdout)
}

func json(_ text: String) -> String {
    let data = (try? JSONSerialization.data(withJSONObject: [text])) ?? Data("[\"\"]".utf8)
    return String(bytes: data.dropFirst().dropLast(), encoding: .utf8) ?? "\"\""
}

func pieces(_ text: String, into count: Int) -> [String] {
    let characters = Array(text)
    let size = max(1, Int((Double(characters.count) / Double(count)).rounded(.up)))
    return stride(from: 0, to: characters.count, by: size).map { start in
        String(characters[start..<min(start + size, characters.count)])
    }
}

func events(for path: String) -> (deltas: [String], end: String) {
    let parts = pieces(config.reply, into: config.chunks)
    guard path.hasSuffix("chat/completions") else {
        let deltas = parts.map { part in
            "event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":0,"
                + "\"delta\":{\"type\":\"text_delta\",\"text\":\(json(part))}}\n\n"
        }
        return (deltas, "event: message_stop\ndata: {\"type\":\"message_stop\"}\n\n")
    }
    let deltas = parts.map { "data: {\"choices\":[{\"delta\":{\"content\":\(json($0))}}]}\n\n" }
    return (deltas, "data: [DONE]\n\n")
}

func respond(_ connection: NWConnection, head: String) {
    requests += 1
    let number = requests
    let lines = head.components(separatedBy: "\r\n")
    let path = lines.first?.split(separator: " ").dropFirst().first.map(String.init) ?? ""
    let headers = lines.dropFirst().map { $0.lowercased() }
    let keyOK = config.key.map { key in
        let key = key.lowercased()
        return headers.contains("x-api-key: \(key)") || headers.contains("authorization: bearer \(key)")
    }
    let send = { (text: String, done: Bool) in
        connection.send(content: Data(text.utf8), isComplete: done, completion: .contentProcessed { _ in
            if done { connection.cancel() }
        })
    }
    if number <= config.failures {
        log("request n=\(number) path=\(path) status=500 key_ok=\(keyOK.map(String.init) ?? "unchecked")")
        send("HTTP/1.1 500 Internal Server Error\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", true)
        return
    }
    log("request n=\(number) path=\(path) status=200 key_ok=\(keyOK.map(String.init) ?? "unchecked")")
    send("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nConnection: close\r\n\r\n", false)
    let (deltas, end) = events(for: path)
    for (index, delta) in deltas.enumerated() {
        queue.asyncAfter(deadline: .now() + config.delay * Double(index)) {
            send(delta, false)
            log("chunk n=\(number) index=\(index + 1)/\(deltas.count)")
        }
    }
    queue.asyncAfter(deadline: .now() + config.delay * Double(deltas.count)) {
        send(end, true)
        log("finished n=\(number)")
    }
}

/// Reads until the headers and the `content-length` body are in, then answers.
func receive(_ connection: NWConnection, buffer: Data) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
        var buffer = buffer
        if let data { buffer.append(data) }
        if let end = buffer.range(of: Data("\r\n\r\n".utf8)) {
            let head = String(bytes: buffer[..<end.lowerBound], encoding: .utf8) ?? ""
            let length = head.components(separatedBy: "\r\n")
                .first { $0.lowercased().hasPrefix("content-length:") }
                .flatMap { Int($0.split(separator: ":")[1].trimmingCharacters(in: .whitespaces)) } ?? 0
            if buffer.count - end.upperBound >= length {
                respond(connection, head: head)
                return
            }
        }
        guard !isComplete, error == nil else {
            connection.cancel()
            return
        }
        receive(connection, buffer: buffer)
    }
}

let listener: NWListener
do {
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: config.port)!)
    listener = try NWListener(using: parameters)
} catch {
    fatalError("cannot listen on 127.0.0.1:\(config.port): \(error)")
}
listener.newConnectionHandler = { connection in
    connection.start(queue: queue)
    receive(connection, buffer: Data())
}
listener.stateUpdateHandler = { state in
    if case .ready = state { log("listening port=\(config.port)") }
    if case .failed(let error) = state { fatalError("listener failed: \(error)") }
}
listener.start(queue: queue)
dispatchMain()
