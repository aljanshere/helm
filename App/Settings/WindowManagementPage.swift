import HelmCore
import SwiftUI

struct WindowManagementPage: View {
    let setWindowGap: (Int) -> Void
    let setScreenGap: (Int) -> Void
    let setCycling: (WindowCycling) -> Void
    @State var windowGap: Int
    @State var screenGap: Int
    @State var cycling: WindowCycling

    private static let gaps = WindowSettings.gapChoices.map { ($0, WindowSettings.gapTitle($0)) }

    var body: some View {
        SettingsForm(header: .windowManagement) {
            SettingsCard {
                SettingsRow(title: "Window Gap", subtitle: "Gap between windows") {
                    PickerField(options: Self.gaps, selection: $windowGap, identifier: "helm.settings.windowGap")
                }
                SettingsRow(title: "Screen Gap", subtitle: "Gap from windows to the screen edge") {
                    PickerField(options: Self.gaps, selection: $screenGap, identifier: "helm.settings.screenGap")
                }
                SettingsRow(title: "Cycling", subtitle: "What pressing a half command again does") {
                    PickerField(
                        options: WindowCycling.allCases.map { ($0, $0.title) }, selection: $cycling,
                        identifier: "helm.settings.windowCycling"
                    )
                }
            }
        }
        .onChange(of: windowGap) { _, gap in setWindowGap(gap) }
        .onChange(of: screenGap) { _, gap in setScreenGap(gap) }
        .onChange(of: cycling) { _, cycling in setCycling(cycling) }
    }
}

extension AppDelegate {
    func makeWindowManagementPage(_ settings: SettingsStore) -> WindowManagementPage {
        WindowManagementPage(
            setWindowGap: { [unowned self] in save($0, for: .windowGap) },
            setScreenGap: { [unowned self] in save($0, for: .screenGap) },
            setCycling: { [unowned self] in save($0, for: .windowCycling) },
            windowGap: settings.value(.windowGap), screenGap: settings.value(.screenGap),
            cycling: settings.value(.windowCycling)
        )
    }
}
