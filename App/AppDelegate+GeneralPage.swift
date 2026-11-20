import HelmCore

extension AppDelegate {
    func makeGeneralPage(_ settings: SettingsStore) -> GeneralPage {
        GeneralPage(
            setHotkey: { [unowned self] combo in save(hotkey: combo) },
            setShowMenuBarIcon: { [unowned self] isOn in
                save(isOn, for: .showMenuBarIcon)
                statusItem.isShown = isOn
            },
            setPopToRootTimeout: { [unowned self] seconds in save(seconds, for: .popToRootTimeout) },
            setWindowMode: { [unowned self] mode in save(mode, for: .windowMode) },
            setShowFavoritesInCompactMode: { [unowned self] isOn in save(isOn, for: .showFavoritesInCompactMode) },
            hotkey: hotkeyCenter?.current,
            showMenuBarIcon: settings.value(.showMenuBarIcon),
            popToRootTimeout: settings.value(.popToRootTimeout),
            windowMode: settings.value(.windowMode),
            showFavoritesInCompactMode: settings.value(.showFavoritesInCompactMode)
        )
    }
}
