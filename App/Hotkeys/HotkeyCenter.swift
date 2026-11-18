import Carbon.HIToolbox
import HelmCore
import os

/// Registers the launcher hotkey and every item hotkey with Carbon. While a hotkey recorder has focus every hotkey is
/// paused, so the recorder receives the keys instead of Carbon.
@MainActor
final class HotkeyCenter {
    enum Target: Equatable {
        case launcher
        case item(ItemID)
    }

    struct RegistrationError: Error {
        let call: String
        let status: OSStatus
    }

    private static let signature = OSType(0x484C_4D31)
    private static let launcherID: UInt32 = 1

    private let log = Logger(subsystem: "com.aljan.helm", category: "hotkeys")
    private let onPress: (Target) -> Void
    private var launcherRef: EventHotKeyRef?
    private var itemRefs: [EventHotKeyRef] = []
    /// `EventHotKeyID.id` of `itemTargets[n]` is `n + 2`.
    private var itemTargets: [ItemID] = []
    private var items: [ItemID: KeyCombo] = [:]
    private(set) var current: KeyCombo?
    private(set) var isPaused = false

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
        guard installed == noErr else { throw RegistrationError(call: "InstallEventHandler", status: installed) }
    }

    private func pressed(_ id: UInt32) {
        if id == Self.launcherID {
            onPress(.launcher)
        } else if itemTargets.indices.contains(Int(id) - 2) {
            onPress(.item(itemTargets[Int(id) - 2]))
        }
    }

    /// Sets the launcher hotkey. A combo Carbon refuses throws and keeps the previous one, even while paused.
    func register(_ combo: KeyCombo?) throws {
        // Carbon refuses a second registration of the same keys.
        guard combo != current else { return }
        let registered = try combo.map { try Self.register($0, id: Self.launcherID) }
        if let launcherRef { UnregisterEventHotKey(launcherRef) }
        launcherRef = registered
        current = combo
        if isPaused, let registered {
            UnregisterEventHotKey(registered)
            launcherRef = nil
        }
    }

    func registerItems(_ hotkeys: [ItemID: KeyCombo]) {
        unregisterItems()
        items = hotkeys
        if !isPaused { registerItemRefs() }
    }

    func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        if paused {
            if let launcherRef { UnregisterEventHotKey(launcherRef) }
            launcherRef = nil
            unregisterItems()
            return
        }
        do {
            launcherRef = try current.map { try Self.register($0, id: Self.launcherID) }
        } catch {
            log.error("hotkey \(self.current?.description ?? "none", privacy: .public) failed to register: \(error)")
        }
        registerItemRefs()
    }

    private func registerItemRefs() {
        for (item, combo) in items.sorted(by: { $0.key.raw < $1.key.raw }) {
            do {
                itemRefs.append(try Self.register(combo, id: UInt32(itemTargets.count + 2)))
                itemTargets.append(item)
            } catch {
                log.error("""
                    item hotkey \(combo.description, privacy: .public) for \(item.raw, privacy: .public) \
                    failed to register: \(error)
                    """)
            }
        }
    }

    private func unregisterItems() {
        itemRefs.forEach { UnregisterEventHotKey($0) }
        itemRefs = []
        itemTargets = []
    }

    private static func register(_ combo: KeyCombo, id: UInt32) throws -> EventHotKeyRef {
        var registered: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(combo.keyCode), combo.carbonModifiers, EventHotKeyID(signature: signature, id: id),
            GetApplicationEventTarget(), 0, &registered
        )
        guard status == noErr, let registered else {
            throw RegistrationError(call: "RegisterEventHotKey", status: status)
        }
        return registered
    }
}
