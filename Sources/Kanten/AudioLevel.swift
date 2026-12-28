import CoreAudio
import Foundation

/// Volume of the current output device, or level of the current microphone.
final class AudioLevel: Adjustable {
    let isInput: Bool
    /// Level before muting, in case the device has no mute switch of its own.
    private var remembered: Double?

    init(isInput: Bool) { self.isInput = isInput }

    var hint: String {
        isInput ? tr("This microphone cannot be adjusted", "Dieses Mikrofon lässt sich nicht regeln")
            : tr("This audio device has no volume control", "Dieses Tongerät hat keinen Lautstärkeregler")
    }

    private var device: AudioObjectID? {
        let which = isInput ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
        var a = AudioObjectPropertyAddress(mSelector: which, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(kAudioObjectUnknown), n = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &id) == noErr,
              id != kAudioObjectUnknown else { return nil }
        return id
    }
    /// "vmvc" = main volume, the same value the volume keys use.
    private static let mainVolume = AudioObjectPropertySelector(0x766D_7663)

    private func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: isInput ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }
    private func isSettable(_ id: AudioObjectID, _ a: inout AudioObjectPropertyAddress) -> Bool {
        var yes: DarwinBoolean = false
        return AudioObjectHasProperty(id, &a) && AudioObjectIsPropertySettable(id, &a, &yes) == noErr && yes.boolValue
    }

    func read() -> Double? {
        guard let id = device else { return nil }
        var a = address(Self.mainVolume), value: Float32 = 0, n = UInt32(4)
        guard isSettable(id, &a), AudioObjectGetPropertyData(id, &a, 0, nil, &n, &value) == noErr else { return nil }
        return Double(value)
    }
    func set(_ value: Double) {
        guard let id = device else { return }
        // Up means people want to hear something. Down does not, so what is muted stays muted.
        let staysMuted = muteSwitch(id) == true && value <= (read() ?? 0)
        setLevel(value, id)
        if muteSwitch(id) != nil { setMute(value <= 0 || staysMuted, id) }
    }
    private func setLevel(_ value: Double, _ id: AudioObjectID) {
        var a = address(Self.mainVolume), v = Float32(value)
        AudioObjectSetPropertyData(id, &a, 0, nil, 4, &v)
    }

    /// `nil` if the device has no mute switch of its own.
    private func muteSwitch(_ id: AudioObjectID) -> Bool? {
        var a = address(kAudioDevicePropertyMute), now: UInt32 = 0, n = UInt32(4)
        guard isSettable(id, &a), AudioObjectGetPropertyData(id, &a, 0, nil, &n, &now) == noErr else { return nil }
        return now != 0
    }
    private func setMute(_ mute: Bool, _ id: AudioObjectID) {
        var a = address(kAudioDevicePropertyMute), target: UInt32 = mute ? 1 : 0
        if muteSwitch(id) != mute { AudioObjectSetPropertyData(id, &a, 0, nil, 4, &target) }
    }
    var isMuted: Bool? {
        guard let id = device else { return nil }
        if let s = muteSwitch(id) { return s }
        return read().map { $0 == 0 }
    }
    /// Returns the new state, `nil` if it does not work.
    func toggleMute() -> Bool? {
        guard let id = device else { return nil }
        if let now = muteSwitch(id) {
            setMute(!now, id)
            return muteSwitch(id) == !now ? !now : nil
        }
        guard let value = read() else { return nil }
        if value > 0 { remembered = value; setLevel(0, id); return true }
        setLevel(remembered ?? 0.5, id)
        return false
    }
}
