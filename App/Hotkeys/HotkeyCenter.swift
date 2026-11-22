import Carbon.HIToolbox
import ErrorReports
import HelmCore
import os

@MainActor
final class HotkeyCenter {
    enum Target: Equatable {
        case launcher, popToRoot
        case item(ItemID)
    }

    enum CarbonCall: String, CaseIterable {
        case installEventHandler = "InstallEventHandler", registerEventHotKey = "RegisterEventHotKey"
    }

    struct RegistrationError: ReportableError {
        let call: CarbonCall
        let status: OSStatus
        var reportedCause: ReportMessage { "\(code: call) OSStatus \(status)" }
    }

    private static let signature = OSType(0x484C_4D31)
    private static let launcherID: UInt32 = 1
    private static let popToRootID = UInt32.max

    private let log = Logger(subsystem: "com.aljan.helm", category: "hotkeys")
    private let onPress: (Target) -> Void
    private var launcherRef: EventHotKeyRef?
    private var popToRootRef: EventHotKeyRef?
    private var itemRefs: [EventHotKeyRef] = []
    private var itemTargets: [UInt32: ItemID] = [:]
    private var items: [ItemID: KeyCombo] = [:]
    private(set) var current: KeyCombo?
    private(set) var isPaused = false
    private var systemHotkeysOff: UnsafeMutableRawPointer?
    /// Called after the set of registered combos changes.
    var onChange: (() -> Void)?

    /// The combos macOS hands to Helm right now. Their key-downs never reach the focused app.
    var registered: Set<KeyCombo> {
        var combos = Set(itemTargets.values.compactMap { items[$0] })
        if launcherRef != nil, let current { combos.insert(current) }
        if popToRootRef != nil { combos.insert(ShortcutTable.keys(for: .popToRoot)) }
        return combos
    }

    init(onPress: @escaping (Target) -> Void) throws {
        self.onPress = onPress
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let userData, let event else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let read = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID
            )
            guard read == noErr else { return read }
            let center = Unmanaged<HotkeyCenter>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { center.pressed(hotKeyID.id) }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
        guard installed == noErr else { throw RegistrationError(call: .installEventHandler, status: installed) }
    }

    private func pressed(_ id: UInt32) {
        if id == Self.launcherID {
            onPress(.launcher)
        } else if id == Self.popToRootID {
            onPress(.popToRoot)
        } else if let item = itemTargets[id] {
            onPress(.item(item))
        }
    }

    /// macOS opens its Games overlay on ⌘Esc before the panel sees the key, so Helm holds ⌘Esc as a hotkey only
    /// while the panel shows.
    func holdPopToRoot(_ holds: Bool) {
        defer { onChange?() }
        if let popToRootRef {
            UnregisterEventHotKey(popToRootRef)
            self.popToRootRef = nil
        }
        guard holds else { return }
        do {
            popToRootRef = try Self.register(ShortcutTable.keys(for: .popToRoot), id: Self.popToRootID)
        } catch {
            log.reportError("⌘Esc failed to register: \(error)")
        }
    }

    func register(_ combo: KeyCombo?) throws {
        // Carbon refuses a second registration of the same keys.
        guard combo != current else { return }
        let registered = try combo.map { try Self.register($0, id: Self.launcherID) }
        defer { onChange?() }
        if let launcherRef { UnregisterEventHotKey(launcherRef) }
        launcherRef = registered
        current = combo
        if isPaused, let registered {
            UnregisterEventHotKey(registered)
            launcherRef = nil
        }
    }

    func registerItems(_ hotkeys: [ItemID: KeyCombo]) {
        defer { onChange?() }
        unregisterItems()
        items = hotkeys
        if !isPaused { registerItemRefs() }
    }

    /// A recorder pauses every hotkey, macOS's own included: Spotlight would take ⌘Space before the recorder saw
    /// it, so the recorder could not say the keys are taken.
    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        defer { onChange?() }
        isPaused = paused
        if paused {
            if let launcherRef { UnregisterEventHotKey(launcherRef) }
            launcherRef = nil
            unregisterItems()
            systemHotkeysOff = PushSymbolicHotKeyMode(OptionBits(kHIHotKeyModeAllDisabled))
            return
        }
        if let systemHotkeysOff { PopSymbolicHotKeyMode(systemHotkeysOff) }
        systemHotkeysOff = nil
        do {
            launcherRef = try current.map { try Self.register($0, id: Self.launcherID) }
        } catch {
            log.reportError("""
                hotkey \(self.current?.description ?? "none", privacy: .public) failed to register: \(error)
                """)
        }
        registerItemRefs()
    }

    private func registerItemRefs() {
        for (item, combo) in items.sorted(by: { $0.key.raw < $1.key.raw }) {
            do {
                let id = Self.launcherID + 1 + UInt32(itemTargets.count)
                itemRefs.append(try Self.register(combo, id: id))
                itemTargets[id] = item
            } catch {
                log.reportError("""
                    item hotkey \(combo.description, privacy: .public) for \(item.raw, privacy: .public) \
                    failed to register: \(error)
                    """)
            }
        }
    }

    private func unregisterItems() {
        itemRefs.forEach { UnregisterEventHotKey($0) }
        itemRefs = []
        itemTargets = [:]
    }

    private static func register(_ combo: KeyCombo, id: UInt32) throws -> EventHotKeyRef {
        var registered: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(combo.keyCode), combo.carbonModifiers, EventHotKeyID(signature: signature, id: id),
            GetApplicationEventTarget(), 0, &registered
        )
        guard status == noErr, let registered else {
            throw RegistrationError(call: .registerEventHotKey, status: status)
        }
        return registered
    }
}
