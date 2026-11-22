import CoreAudio
import HelmCore

enum AudioMute {
    static func toggle() throws {
        var device = AudioObjectID(kAudioObjectUnknown)
        var defaultOutput = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try check(AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &defaultOutput, 0, nil, &size, &device
        ), "Read the Output Device", .readOutputDeviceFailed)
        var mute = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard device != kAudioObjectUnknown, AudioObjectHasProperty(device, &mute) else {
            throw SystemCommandError("The Output Device Has No Mute Control", reason: .noMuteControl)
        }
        var muted: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        try check(AudioObjectGetPropertyData(device, &mute, 0, nil, &size, &muted), "Read Mute", .readMuteFailed)
        muted = muted == 0 ? 1 : 0
        try check(AudioObjectSetPropertyData(device, &mute, 0, nil, size, &muted), "Set Mute", .setMuteFailed)
    }

    private static func check(_ status: OSStatus, _ step: String, _ reason: SystemCommandError.Reason) throws {
        guard status == noErr else {
            throw SystemCommandError("Failed to \(step) (\(status))", reason: reason, status: status)
        }
    }
}
