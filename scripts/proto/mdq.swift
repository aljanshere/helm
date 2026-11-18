import Foundation
import CoreServices
// P1a: MDQuery C API, name match, short + long queries
func mdq(_ q: String) -> (Int, Double) {
  let t = Date()
  let s = "kMDItemFSName == \"*\(q)*\"cd" as CFString
  let query = MDQueryCreate(kCFAllocatorDefault, s, nil, nil)!
  MDQuerySetMaxCount(query, 200)
  MDQueryExecute(query, CFOptionFlags(kMDQuerySynchronous.rawValue))
  return (MDQueryGetResultCount(query), Date().timeIntervalSince(t) * 1000)
}
for q in ["a", "re", "read", "readme", "package.json"] { let (n, ms) = mdq(q); print(String(format: "MDQuery %-14@ results=%4d  %.1f ms", q as NSString, n, ms)) }
// P1b: NSMetadataQuery
class Runner: NSObject {
  let mq = NSMetadataQuery(); var t = Date(); var q = ""
  func run(_ q: String) {
    self.q = q; t = Date()
    mq.predicate = NSPredicate(format: "%K LIKE[cd] %@", NSMetadataItemFSNameKey, "*\(q)*")
    mq.searchScopes = [NSMetadataQueryLocalComputerScope]
    NotificationCenter.default.addObserver(self, selector: #selector(done), name: .NSMetadataQueryDidFinishGathering, object: mq)
    mq.start()
  }
  @objc func done() { mq.stop(); print(String(format: "NSMetadataQuery %-6@ results=%5d  %.1f ms", q as NSString, mq.resultCount, Date().timeIntervalSince(t) * 1000)); CFRunLoopStop(CFRunLoopGetMain()) }
}
for q in ["re", "readme"] { let r = Runner(); r.run(q); CFRunLoopRunInMode(.defaultMode, 20, false) }
