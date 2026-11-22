import AppKit
import HelmCore

/// Every process Helm can see, refreshed every 2 seconds while the screen is on top and the panel shows. Sampling
/// runs off the main thread; a keystroke only filters the last sample.
final class KillProcessScreen: ListScreenController, HeaderCustomizing, PanelShowObserver {
    private static let sorts: [PickerOption<String>] = [
        PickerOption(value: ProcessSort.cpu.rawValue, title: "CPU", icon: .symbol("cpu")),
        PickerOption(value: ProcessSort.memory.rawValue, title: "Memory", icon: .symbol("memorychip"))
    ]
    /// The sort stays for the app session.
    private static var sort = ProcessSort.cpu
    private static let interval: TimeInterval = 2

    let searchPlaceholder = "Search by name or PID…"
    private let sortButton = PickerButton(identifier: "helm.processes.sort")
    private let sampler = ProcessSampler()
    private(set) var records: [ProcessRecord] = []
    private var searchText = ""
    private var hasLoaded = false
    private var isSampling = false
    private var timer: Timer?
    private var kills = 0
    /// After a kill, a key pressed before a sample taken after it shows runs nothing, so a quick second ↵ never signals
    /// the same process again or asks about it twice.
    private(set) var killGate = AlertKeyGate(shownAt: 0)

    var headerAccessory: NSView { sortButton }

    init() {
        super.init(title: "Kill Process", icon: KillProcessCommand.icon, sectionTitle: "Processes")
        sortButton.options = Self.sorts
        sortButton.selected = Self.sort.rawValue
        sortButton.onPick = { [unowned self] value in
            Self.sort = ProcessSort(rawValue: value) ?? .cpu
            filter(searchText)
        }
    }

    /// The row the action ran on stays selected while listed. Once it ends nothing is selected until the user moves or
    /// types, so ↵ never reaches a row that moved into its place.
    func killSent(from record: ProcessRecord) {
        kills += 1
        killGate = AlertKeyGate(shownAt: .infinity)
        results.hold(RootItem(process: record).id)
    }

    /// ⌘P opens and closes the sort dropdown.
    func openFilter() {
        sortButton.toggle()
    }

    /// Push, a pop back to this screen, and a cleared search all filter it, so a stopped refresh starts again here.
    override func filter(_ text: String, keeping kept: ItemID? = nil) {
        searchText = text
        startRefreshing()
        let rows = ProcessList.rows(records, query: text, sort: Self.sort)
        show(rows.map(RootItem.init(process:)), section: "Processes", keeping: kept)
    }

    /// "No Results" waits for the first sample, so it never flashes while the list loads.
    override func show(_ rows: [RootItem], section title: String, keeping kept: ItemID?) {
        super.show(rows, section: title, keeping: kept)
        if !hasLoaded { emptyState.isHidden = true }
    }

    func panelWillShow() {
        startRefreshing()
    }

    private func stopRefreshing() {
        timer?.invalidate()
        timer = nil
    }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        stopRefreshing()
    }

    private func startRefreshing() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            MainActor.assumeIsolated { self.tick() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        refresh()
    }

    /// A screen pushed over this one skips the sample; a hidden panel stops the timer until the next show.
    private func tick() {
        guard view.window?.isVisible == true else { return stopRefreshing() }
        guard !view.isHiddenOrHasHiddenAncestor else { return }
        refresh()
    }

    /// The first sample has no CPU yet, so the first load takes a second one 250 ms later. The selection follows the
    /// top row until the user moves it, then stays on the user's process. After the first load a refresh scrolls only
    /// when the user's process ended on its own, to the top row that replaced it, so the list never moves under the
    /// user. A killed process leaves no selection behind (`killSent`).
    func refresh() {
        guard !isSampling else { return }
        isSampling = true
        let appNames = Dictionary(NSWorkspace.shared.runningApplications.compactMap { app in
            app.localizedName.map { (app.processIdentifier, $0) }
        }) { first, _ in first }
        let isFirst = !hasLoaded
        let kills = kills
        Task { [weak self, sampler] in
            if isFirst {
                _ = await sampler.sample(appNames: appNames)
                try? await Task.sleep(for: .milliseconds(250))
            }
            let records = await sampler.sample(appNames: appNames)
            guard let self else { return }
            isSampling = false
            self.records = records
            hasLoaded = true
            let rows = ProcessList.rows(records, query: searchText, sort: Self.sort)
            let kept = results.pickedItem
            show(rows.map(RootItem.init(process:)), section: "Processes", keeping: kept)
            if !isFirst, kept == nil || results.pickedItem != nil { results.keepScrollPosition() }
            if kills == self.kills { killGate = AlertKeyGate(shownAt: ProcessInfo.processInfo.systemUptime) }
        }
    }
}
