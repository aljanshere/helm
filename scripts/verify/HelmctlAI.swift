import AppKit

/// Quick AI `count` times: the hotkey, the query, then Tab, timed until the AI Chat window is on screen; then ⌘W once
/// the reply had time to stream. Helm's own `ai_window_ms` and `ai_first_token_ms` lines are read back from the log.
func perfAI(_ options: Options) {
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    func chatOnScreen() -> Bool {
        windowRecords(.optionOnScreenOnly).contains { $0.ownerPID == pid && $0.layer == 0 }
    }
    guard !chatOnScreen(), !panelOnScreen(pid) else { fail("close AI Chat and the launcher before the run") }
    let query = options.thenType ?? "hello"
    let start = Date()
    var samples: [Double] = []
    for _ in 0..<options.count {
        post(combo(launcherHotkey))
        guard waitUntil(timeout: 1, { panelOnScreen(pid) }) else { fail("the launcher did not show") }
        Thread.sleep(forTimeInterval: 0.25)
        for character in query {
            postText(String(character))
            Thread.sleep(forTimeInterval: 0.03)
        }
        Thread.sleep(forTimeInterval: 0.3)
        let tab = DispatchTime.now().uptimeNanoseconds
        post(combo("tab"))
        while !chatOnScreen() {
            guard elapsedMS(since: tab) < 2000 else { fail("AI Chat did not show within 2 s of Tab") }
            usleep(250)
        }
        samples.append(elapsedMS(since: tab))
        Thread.sleep(forTimeInterval: 1.5)
        post(combo("cmd+w"))
        guard waitUntil(timeout: 1, { !chatOnScreen() }) else { fail("⌘W did not close AI Chat within 1 s") }
        Thread.sleep(forTimeInterval: 0.3)
    }
    Thread.sleep(forTimeInterval: 1)
    let lines = logMessages(since: start, category: "perf", pid: pid)
    let window = lines.compactMap { metric("ai_window_ms", in: $0) }
    let firstToken = lines.compactMap { metric("ai_first_token_ms", in: $0) }
    func summary(_ values: [Double]) -> [String: Any] {
        ["n": values.count, "p50_ms": percentile(0.5, of: values) ?? -1, "p95_ms": percentile(0.95, of: values) ?? -1,
         "max_ms": values.max() ?? -1, "samples_ms": values]
    }
    emit(["tab_to_window_on_screen": summary(samples), "ai_window_ms": summary(window),
          "ai_first_token_ms": summary(firstToken)])
}
