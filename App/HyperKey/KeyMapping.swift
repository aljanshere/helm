import HelmCore
import IOKit.hid

/// Sets or removes Helm's Caps Lock to F18 entry on each keyboard service, keeping entries Helm did not add.
/// shortcut: a keyboard connected after this runs keeps Caps Lock; reapply on IOHID service-added if that matters.
enum KeyMapping {
    /// Returns the number of keyboard services that refused the new mapping.
    @discardableResult
    static func set(enabled: Bool) -> Int {
        let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
        let services = IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient] ?? []
        let key = kIOHIDUserKeyUsageMapKey as CFString
        let keyboards = services.filter {
            IOHIDServiceClientConformsTo($0, UInt32(kHIDPage_GenericDesktop), UInt32(kHIDUsage_GD_Keyboard)) != 0
        }
        return keyboards.count(where: { service in
            let current = IOHIDServiceClientCopyProperty(service, key) as? [UserKeyMapping.Entry] ?? []
            let entries = UserKeyMapping.entries(from: current, enabled: enabled)
            return !IOHIDServiceClientSetProperty(service, key, entries as CFArray)
        })
    }
}
