import HelmCore
import Testing

struct UserKeyMappingTests {
    let escapeToGrave: UserKeyMapping.Entry = [
        UserKeyMapping.sourceKey: 0x7_0000_0029, UserKeyMapping.destinationKey: 0x7_0000_0035
    ]

    @Test func enablingAddsHelmsEntryAfterOthers() {
        let entries = UserKeyMapping.entries(from: [escapeToGrave], enabled: true)
        #expect(entries == [escapeToGrave, UserKeyMapping.helmEntry])
    }

    @Test func enablingTwiceKeepsOneEntry() {
        let once = UserKeyMapping.entries(from: [], enabled: true)
        #expect(UserKeyMapping.entries(from: once, enabled: true) == [UserKeyMapping.helmEntry])
    }

    @Test func disablingRemovesOnlyHelmsEntry() {
        let current = [UserKeyMapping.helmEntry, escapeToGrave]
        #expect(UserKeyMapping.entries(from: current, enabled: false) == [escapeToGrave])
    }

    @Test func anotherCapsLockMappingIsKept() {
        let capsToEscape: UserKeyMapping.Entry = [
            UserKeyMapping.sourceKey: UserKeyMapping.capsLock, UserKeyMapping.destinationKey: 0x7_0000_0029
        ]
        #expect(UserKeyMapping.entries(from: [capsToEscape], enabled: false) == [capsToEscape])
    }
}
