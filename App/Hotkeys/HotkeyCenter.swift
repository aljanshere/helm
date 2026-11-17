import Carbon.HIToolbox
import HelmCore

@MainActor
final class HotkeyCenter {
    struct RegistrationError: Error {
        let call: String
        let status: OSStatus
    }

    private let onPress: () -> Void
    private var hotKey: EventHotKeyRef?

    init(combo: KeyCombo, onPress: @escaping () -> Void) throws {
        self.onPress = onPress
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            let center = Unmanaged<HotkeyCenter>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { center.onPress() }
            return noErr
        }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), nil)
        guard installed == noErr else { throw RegistrationError(call: "InstallEventHandler", status: installed) }
        let registered = RegisterEventHotKey(
            UInt32(combo.keyCode),
            combo.carbonModifiers,
            EventHotKeyID(signature: OSType(0x484C_4D31), id: 1),
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        guard registered == noErr else { throw RegistrationError(call: "RegisterEventHotKey", status: registered) }
    }
}
