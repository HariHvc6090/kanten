import CoreAudio
import CoreMediaIO
import Foundation

/// Is a microphone or a camera in use? macOS tells this without any permission, but not by whom.
enum CallDetector {
    static var isInCall: Bool { isMicrophoneOn || isCameraOn }

    static var isMicrophoneOn: Bool {
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(kAudioObjectUnknown), n = UInt32(4), on: UInt32 = 0
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &n, &id) == noErr, id != kAudioObjectUnknown else { return false }
        a.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        a.mScope = kAudioObjectPropertyScopeInput
        return AudioObjectGetPropertyData(id, &a, 0, nil, &n, &on) == noErr && on != 0
    }
    static var isCameraOn: Bool {
        var a = CMIOObjectPropertyAddress(mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices), mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal), mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size = UInt32(0), used = UInt32(0)
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &a, 0, nil, &size) == noErr, size > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / 4)
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &a, 0, nil, size, &used, &ids) == noErr else { return false }
        a.mSelector = CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere)
        return ids.contains { id in
            var on = UInt32(0)
            return CMIOObjectGetPropertyData(id, &a, 0, nil, 4, &used, &on) == noErr && on != 0
        }
    }
}
