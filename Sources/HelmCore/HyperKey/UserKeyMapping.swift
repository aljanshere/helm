/// Helm's entry in a keyboard service's `UserKeyMapping`: Caps Lock to F18, as HID usages.
public enum UserKeyMapping {
    public typealias Entry = [String: Int]

    public static let sourceKey = "HIDKeyboardModifierMappingSrc"
    public static let destinationKey = "HIDKeyboardModifierMappingDst"
    public static let capsLock = 0x7_0000_0039
    public static let f18 = 0x7_0000_006D
    public static let helmEntry: Entry = [sourceKey: capsLock, destinationKey: f18]

    /// The service's entries with Helm's added or removed. Entries Helm did not add stay as they are.
    public static func entries(from current: [Entry], enabled: Bool) -> [Entry] {
        let others = current.filter { $0 != helmEntry }
        return enabled ? others + [helmEntry] : others
    }
}
