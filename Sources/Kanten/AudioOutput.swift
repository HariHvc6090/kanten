import CoreAudio
import Foundation

/// The devices sound can come out of.
enum AudioOutput {
    struct Device: Equatable { let id: AudioObjectID, name: String }

    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static func number(_ id: AudioObjectID, _ a: AudioObjectPropertyAddress) -> UInt32? {
        var a = a, value: UInt32 = 0, n = UInt32(4)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &n, &value) == noErr ? value : nil
    }
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    /// Everything that is connected. Virtual devices of other apps only get in the way when switching.
    static func devices(withVirtual: Bool = false) -> [Device] {
        var a = address(kAudioHardwarePropertyDevices), n = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &n) == noErr, n > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(n) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &n, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            guard number(id, address(kAudioDevicePropertyDeviceCanBeDefaultDevice, kAudioDevicePropertyScopeOutput)) == 1 else { return nil }
            let kind = number(id, address(kAudioDevicePropertyTransportType)) ?? 0
            guard withVirtual || ![kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate].contains(kind) else { return nil }
            var a = address(kAudioObjectPropertyName), name: Unmanaged<CFString>?, n = UInt32(MemoryLayout<CFString?>.size)
            guard AudioObjectGetPropertyData(id, &a, 0, nil, &n, &name) == noErr, let name else { return nil }
            return Device(id: id, name: name.takeRetainedValue() as String)
        }
    }
    static var current: AudioObjectID? { number(system, address(kAudioHardwarePropertyDefaultOutputDevice)) }

    static func use(_ id: AudioObjectID) -> Bool {
        var a = address(kAudioHardwarePropertyDefaultOutputDevice), id = id
        return AudioObjectSetPropertyData(system, &a, 0, nil, 4, &id) == noErr
    }
    /// Switches to the next one. `nil` if there is no other.
    static func next(in devices: [Device] = devices()) -> Device? {
        let now = devices.firstIndex { $0.id == current }
        guard let new = devices.isEmpty ? nil : devices[((now ?? -1) + 1) % devices.count], new.id != current, use(new.id) else { return nil }
        return new
    }
}
