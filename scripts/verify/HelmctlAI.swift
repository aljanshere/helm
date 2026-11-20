import AppKit

/// Quick AI `count` times: the hotkey, the query, then Tab. A build that opens the AI Chat window is timed until the
/// window is on screen and closed with ⌘W; a build that shows Quick AI in the launcher keeps the panel up, and Esc
/// twice goes back and hides it. Helm's own `ai_window_ms`, `push_render_ms` for Quick AI, and `ai_first_token_ms`
/// lines are read back from the log.
func perfAI(_ options: Options) {
    guard let pid = helmPID(options) else { fail("\(options.bundleID) is not running") }
    guard !chatOnScreen(pid), !panelOnScreen(pid) else { fail("close AI Chat and the launcher before the run") }
    let query = options.thenType ?? "hello"
    let start = Date()
    let samples = (0..<options.count).compactMap { _ in quickAI(pid, query: query) }
    Thread.sleep(forTimeInterval: 1)
    let lines = logMessages(since: start, category: "perf", pid: pid)
    let window = lines.compactMap { metric("ai_window_ms", in: $0) }
    let quickAI = lines.filter { $0.contains("command=helm.quick-ai") }.compactMap { metric("push_render_ms", in: $0) }
    let firstToken = lines.compactMap { metric("ai_first_token_ms", in: $0) }
    func summary(_ values: [Double]) -> [String: Any] {
        ["n": values.count, "p50_ms": percentile(0.5, of: values) ?? -1, "p95_ms": percentile(0.95, of: values) ?? -1,
         "max_ms": values.max() ?? -1, "samples_ms": values]
    }
    emit(["tab_to_window_on_screen": summary(samples), "ai_window_ms": summary(window),
          "quick_ai_render_ms": summary(quickAI), "ai_first_token_ms": summary(firstToken)])
}

private func chatOnScreen(_ pid: Int) -> Bool {
    windowRecords(.optionOnScreenOnly).contains { $0.ownerPID == pid && $0.layer == 0 }
}

/// One Quick AI run. Returns Tab to the AI Chat window on screen, or nil when the chat shows in the launcher.
private func quickAI(_ pid: Int, query: String) -> Double? {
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
    // The launcher hides within a frame of Tab when AI Chat opens, so a panel still up after 300 ms is Quick AI.
    var inPanel = false
    while !chatOnScreen(pid), !inPanel {
        inPanel = elapsedMS(since: tab) > 300 && panelOnScreen(pid)
        guard elapsedMS(since: tab) < 2000 else { fail("AI Chat did not show within 2 s of Tab") }
        usleep(250)
    }
    let sample = inPanel ? nil : elapsedMS(since: tab)
    Thread.sleep(forTimeInterval: 1.5)
    if inPanel {
        post(combo("esc"))
        Thread.sleep(forTimeInterval: 0.3)
        post(combo("esc"))
        guard waitUntil(timeout: 1, { !panelOnScreen(pid) }) else { fail("Esc did not hide the launcher") }
    } else {
        post(combo("cmd+w"))
        guard waitUntil(timeout: 1, { !chatOnScreen(pid) }) else { fail("⌘W did not close AI Chat within 1 s") }
    }
    Thread.sleep(forTimeInterval: 0.3)
    return sample
}
