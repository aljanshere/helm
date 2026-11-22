import AudioToolbox
import CoreAudio
import HelmCore

/// Mute and volume of the default output device.
enum AudioOutput {
    static func toggleMute() throws {
        let device = try defaultDevice()
        var mute = address(kAudioDevicePropertyMute)
        guard AudioObjectHasProperty(device, &mute) else {
            throw SystemCommandError("The Output Device Has No Mute Control", reason: .noMuteControl)
        }
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        try check(AudioObjectGetPropertyData(device, &mute, 0, nil, &size, &muted), "Read Mute", .readMuteFailed)
        muted = muted == 0 ? 1 : 0
        try check(AudioObjectSetPropertyData(device, &mute, 0, nil, size, &muted), "Set Mute", .setMuteFailed)
    }

    /// Returns the volume, from 0 to 1, that the device reports after the change.
    static func changeVolume(_ change: SystemCommand.VolumeChange) throws -> Double {
        let device = try defaultDevice()
        var volume = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        guard AudioObjectHasProperty(device, &volume) else {
            throw SystemCommandError("The Output Device Has No Volume Control", reason: .noVolumeControl)
        }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        try check(
            AudioObjectGetPropertyData(device, &volume, 0, nil, &size, &value), "Read Volume", .readVolumeFailed
        )
        value = Float32(change.applied(to: Double(value)))
        try check(AudioObjectSetPropertyData(device, &volume, 0, nil, size, &value), "Set Volume", .setVolumeFailed)
        try check(
            AudioObjectGetPropertyData(device, &volume, 0, nil, &size, &value), "Read Volume", .readVolumeFailed
        )
        return Double(value)
    }

    private static func defaultDevice() throws -> AudioObjectID {
        var device = AudioObjectID(kAudioObjectUnknown)
        var defaultOutput = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try check(AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &defaultOutput, 0, nil, &size, &device
        ), "Read the Output Device", .readOutputDeviceFailed)
        guard device != kAudioObjectUnknown else {
            throw SystemCommandError("No Output Device", reason: .noOutputDevice)
        }
        return device
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain
        )
    }

    private static func check(_ status: OSStatus, _ step: String, _ reason: SystemCommandError.Reason) throws {
        guard status == noErr else {
            throw SystemCommandError("Failed to \(step) (\(status))", reason: reason, status: status)
        }
    }
}
