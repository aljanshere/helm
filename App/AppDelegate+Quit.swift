import AppKit

extension AppDelegate {
    /// Quit waits for the notes flush and for clipboard writes in flight. A failed flush cancels the quit.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            let flushed = await notes?.flushForQuit() ?? true
            await clipboardHistory?.finishWrites(timeout: 5)
            sender.reply(toApplicationShouldTerminate: flushed)
        }
        return .terminateLater
    }
}
