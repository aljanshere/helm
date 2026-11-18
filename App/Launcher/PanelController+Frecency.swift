import AppKit
import HelmCore

extension PanelController {
    func resetRanking(_ item: ItemID) {
        closeActionPanel()
        send(.commandRan(closesWindow: false, at: Date()))
        Task { [weak self, frecencyStore, log] in
            do {
                try await frecencyStore.delete(item)
            } catch {
                log.error("frecency.delete failed item=\(item.raw, privacy: .public): \(error, privacy: .public)")
                self?.toast.show("Failed to Reset Ranking", style: .failure)
                return
            }
            guard let self else { return }
            frecency[item] = nil
            showResults()
            toast.show("Ranking Reset", style: .success)
            log.notice("frecency.reset item=\(item.raw, privacy: .public)")
        }
    }

    func forgetFrecency(_ item: ItemID) {
        frecency[item] = nil
        Task { [frecencyStore, log] in
            do {
                try await frecencyStore.delete(item)
            } catch {
                log.error("frecency.delete failed item=\(item.raw, privacy: .public): \(error, privacy: .public)")
            }
        }
    }

    func recordVisit(_ item: ItemID, term: String) {
        let record = FrecencyRecord.visit(frecency[item], item: item, term: term, at: Date())
        frecency[item] = record
        if navigation.top == nil { showResults() }
        log.notice("frecency.visit item=\(item.raw, privacy: .public) term=\(term, privacy: .public)")
        Task { [frecencyStore, log] in
            do {
                try await frecencyStore.save(record)
            } catch {
                log.error("frecency.save failed item=\(item.raw, privacy: .public): \(error, privacy: .public)")
            }
        }
    }
}
