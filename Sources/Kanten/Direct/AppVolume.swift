import AppKit
import CoreAudio

/// Volume of a single app. macOS hands its sound to Kanten, Kanten passes it on more quietly. No audio driver.
///
/// At 100% Kanten is not involved at all. Nothing is recorded or stored.
final class AppVolume: Adjustable {
    /// The app in front when the swipe began.
    private(set) var app: NSRunningApplication?
    private var processes: [AudioObjectID] = []
    private var levels: [pid_t: Double] = [:]
    private var routes: [pid_t: SoundRoute] = [:]
    private var isWatching = false

    // MARK: Permission

    private enum Answer { case yes, no, open }
    private static let tcc = dlopen("/System/Library/PrivateFrameworks/TCC.framework/TCC", RTLD_NOW)
    private static let service = "kTCCServiceAudioCapture" as CFString
    /// Without the permission macOS would deliver silence, and the app would be mute. So always look first.
    private static var permission: Answer {
        guard let f = dlsym(tcc, "TCCAccessPreflight") else { return .no }
        return [0: .yes, 2: .open][unsafeBitCast(f, to: (@convention(c) (CFString, CFDictionary?) -> Int32).self)(service, nil)] ?? .no
    }
    private static func ask() {
        guard let f = dlsym(tcc, "TCCAccessRequest") else { return }
        unsafeBitCast(f, to: (@convention(c) (CFString, CFDictionary?, @escaping @convention(block) (Bool) -> Void) -> Void).self)(service, nil) { _ in }
    }

    // MARK: Sliding

    var hint: String {
        guard #available(macOS 14.2, *) else { return tr("This needs macOS 14.2 or later", "Das geht erst ab macOS 14.2") }
        if processes.isEmpty { return tr("\(app?.localizedName ?? "This app") is not playing anything", "\(app?.localizedName ?? "Dieses Programm") spielt gerade nichts ab") }
        return tr("Allow Kanten under “System Audio Recording” first", "Erlaub Kanten erst unter „Systemaudioaufnahme“")
    }
    func aim(at app: NSRunningApplication?) {
        self.app = app
        processes = app.map { AppVolume.processes(of: $0.processIdentifier) } ?? []
        if !processes.isEmpty, AppVolume.permission == .open { AppVolume.ask() }
    }
    func read() -> Double? {
        guard #available(macOS 14.2, *), let app, !processes.isEmpty, AppVolume.permission == .yes else { return nil }
        return levels[app.processIdentifier] ?? 1
    }
    func set(_ value: Double) {
        guard let app, read() != nil else { return }
        let pid = app.processIdentifier
        if value >= 0.995 { levels[pid] = nil; routes[pid] = nil; return }
        levels[pid] = value
        if let route = routes[pid] { route.level = Float(value) } else { connect(pid) }
        watch()
    }
    /// Everything back to normal.
    func finish() { levels = [:]; routes = [:] }

    private func connect(_ pid: pid_t) {
        routes[pid] = nil  // the old one has to be gone first
        guard #available(macOS 14.2, *), let level = levels[pid] else { return }
        let all = AppVolume.processes(of: pid)
        guard !all.isEmpty else { return }
        routes[pid] = SoundRoute(processes: all, level: Float(level))
        // If no sound arrives here, better loud than silent.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, let route = routes[pid], !route.isRunning else { return }
            Log.write("app volume: macOS delivers no sound")
            routes[pid] = nil; levels[pid] = nil
        }
    }
    /// Other headphones, a new tab with its own process, or the app is gone: connect again.
    private func watch() {
        guard !isWatching else { return }
        isWatching = true
        for s in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyProcessObjectList] {
            var a = AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, .main) { [weak self] _, _ in
                guard let self else { return }
                for pid in levels.keys {
                    guard NSRunningApplication(processIdentifier: pid) != nil else { levels[pid] = nil; routes[pid] = nil; continue }
                    if let r = routes[pid], r.output == SoundRoute.outputName, r.processes == AppVolume.processes(of: pid) { continue }
                    connect(pid)
                }
            }
        }
    }

    // MARK: Which processes belong to an app

    /// Browsers play their sound in helper processes. macOS knows which app is responsible for them.
    static func processes(of app: pid_t) -> [AudioObjectID] {
        let responsible = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid").map { unsafeBitCast($0, to: (@convention(c) (pid_t) -> pid_t).self) }
        var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var n = UInt32(0)
        guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &n) == noErr, n > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(n) / 4)
        guard AudioObjectGetPropertyData(system, &a, 0, nil, &n, &ids) == noErr else { return [] }
        return ids.filter { id in
            guard let pid: pid_t = value(id, kAudioProcessPropertyPID) else { return false }
            return pid == app || responsible?(pid) == app
        }.sorted()
    }
    private static func value(_ id: AudioObjectID, _ s: AudioObjectPropertySelector) -> pid_t? {
        var a = AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var v = pid_t(0), n = UInt32(MemoryLayout<pid_t>.size)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &n, &v) == noErr ? v : nil
    }
}
