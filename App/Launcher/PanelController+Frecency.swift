import AppKit
import ErrorReports
import HelmCore

extension PanelController {
    func resetRanking(_ item: ItemID) {
        closeActionPanel()
        send(.commandRan(closesWindow: false, at: Date()))
        Task { [weak self, frecencyStore, log] in
            do {
                try await frecencyStore.delete(item)
            } catch {
                log.reportError("frecency.delete failed item=\(item.raw, privacy: .public): \(error, privacy: .public)")
                self?.toast.show("Failed to Reset Ranking", style: .failure)
                return
            }
            guard let self else { return }
            frecency[item] = nil
            if navigation.top == nil { showResults() }
            (navigation.top?.content as? GridScreenController)?.refresh()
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
                log.reportError("frecency.delete failed item=\(item.raw, privacy: .public): \(error, privacy: .public)")
            }
        }
    }

    func recordVisit(_ item: ItemID, term: String) {
        let record = FrecencyRecord.visit(frecency[item], item: item, term: term, at: Date())
        frecency[item] = record
        if navigation.top == nil { showResults() }
        (navigation.top?.content as? GridScreenController)?.refresh()
        log.notice("frecency.visit item=\(item.raw, privacy: .public) term=\(term, privacy: .public)")
        Task { [frecencyStore, log] in
            do {
                try await frecencyStore.save(record)
            } catch {
                log.reportError("frecency.save failed item=\(item.raw, privacy: .public): \(error, privacy: .public)")
            }
        }
    }

    private static let visitDelay: TimeInterval = 0.1

    func open(_ item: RootItem, _ app: AppRecord, recordsVisit: Bool = true) {
        let term = rootSearchTerm
        Task { [weak self, log] in
            do {
                try await NSWorkspace.shared.openApplication(at: app.url, configuration: .init())
            } catch {
                log.reportError("open \(app.url.path, privacy: .public) failed: \(error, privacy: .public)")
                return
            }
            guard recordsVisit else { return }
            try? await Task.sleep(for: .seconds(Self.visitDelay))
            self?.recordVisit(item.id, term: term)
        }
        send(.commandRan(closesWindow: true, at: Date()))
    }
}
