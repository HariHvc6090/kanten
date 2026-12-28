import CoreAudio
import Foundation

/// Takes the sound of some processes, changes its level and sends it to the current output device.
final class SoundRoute {
    let processes: [AudioObjectID]
    let output: String
    /// Read by the audio thread, so nothing that allocates or locks.
    private let wanted = UnsafeMutablePointer<Float>.allocate(capacity: 1)
    private let now = UnsafeMutablePointer<Float>.allocate(capacity: 1)
    private let rounds = UnsafeMutablePointer<Int>.allocate(capacity: 1)
    private var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?

    var level: Float { get { wanted.pointee } set { wanted.pointee = newValue } }
    var isRunning: Bool { rounds.pointee > 0 }

    static var outputName: String? {
        guard let id = AudioOutput.current else { return nil }
        var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceUID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?, n = UInt32(MemoryLayout<CFString?>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &n, &name) == noErr ? name?.takeRetainedValue() as String? : nil
    }

    @available(macOS 14.2, *)
    init?(processes: [AudioObjectID], level: Float) {
        guard let output = SoundRoute.outputName else { return nil }
        self.processes = processes
        self.output = output
        wanted.initialize(to: level); now.initialize(to: 1); rounds.initialize(to: 0)

        let what = CATapDescription(stereoMixdownOfProcesses: processes)
        what.name = "Kanten"
        what.isPrivate = true
        what.muteBehavior = .mutedWhenTapped  // otherwise it would be heard twice
        guard AudioHardwareCreateProcessTap(what, &tap) == noErr else { return nil }
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Kanten", kAudioAggregateDeviceUIDKey: "de.haris.kanten." + UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: output, kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true, kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: output]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: what.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        guard AudioHardwareCreateAggregateDevice(description as CFDictionary, &device) == noErr else { return nil }
        let wanted = wanted, now = now, rounds = rounds
        guard AudioDeviceCreateIOProcIDWithBlock(&callback, device, nil, { _, input, _, output, _ in
            SoundRoute.pass(input, output, from: now.pointee, to: wanted.pointee)
            now.pointee = wanted.pointee
            rounds.pointee += 1
        }) == noErr, AudioDeviceStart(device, callback) == noErr else { return nil }
    }

    /// The level changes evenly over the whole round, otherwise it would crackle.
    static func pass(_ input: UnsafePointer<AudioBufferList>, _ output: UnsafeMutablePointer<AudioBufferList>, from: Float, to: Float) {
        let sources = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)), targets = UnsafeMutableAudioBufferListPointer(output)
        for t in targets { if let data = t.mData { memset(data, 0, Int(t.mDataByteSize)) } }
        // The microphone of a headset comes first, the app always last.
        guard let source = sources.last, let raw = source.mData, source.mNumberChannels > 0 else { return }
        let from32 = raw.assumingMemoryBound(to: Float.self), inChannels = Int(source.mNumberChannels)
        let inFrames = Int(source.mDataByteSize) / 4 / inChannels
        var channel = 0
        for t in targets {
            guard let data = t.mData?.assumingMemoryBound(to: Float.self), t.mNumberChannels > 0 else { continue }
            let channels = Int(t.mNumberChannels), frames = min(inFrames, Int(t.mDataByteSize) / 4 / channels)
            // Left and right, further speakers stay silent.
            for c in 0..<channels where channel + c < 2 {
                let take = min(channel + c, inChannels - 1)
                for f in 0..<frames { data[f * channels + c] = from32[f * inChannels + take] * (from + (to - from) * Float(f) / Float(max(1, frames))) }
            }
            channel += channels
        }
    }

    deinit {
        if let callback { AudioDeviceStop(device, callback); AudioDeviceDestroyIOProcID(device, callback) }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown, #available(macOS 14.2, *) { AudioHardwareDestroyProcessTap(tap) }
        wanted.deallocate(); now.deallocate(); rounds.deallocate()
    }
}
