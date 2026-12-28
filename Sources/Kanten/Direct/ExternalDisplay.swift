import CoreGraphics
import Foundation
import IOKit
import KantenCore

/// Brightness of an external monitor on Apple silicon. Kanten talks to the monitor itself, like the buttons on its case.
final class ExternalDisplay {
    private typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private static let lib = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
    private static func function<T>(_ name: String, _ type: T.Type, in library: UnsafeMutableRawPointer? = lib) -> T? {
        dlsym(library, name).map { unsafeBitCast($0, to: type) }
    }

    private let service: CFTypeRef
    /// Monitors are slow, one message takes about 50 ms.
    private let queue = DispatchQueue(label: "kanten.monitor", qos: .userInitiated)
    private let lock = NSLock()
    private var maximum = 100.0
    private var known: (value: Double, time: Double)?
    private var wanted: Double?

    private init(service: CFTypeRef) { self.service = service }

    // MARK: Finding

    private static var found: [CGDirectDisplayID: ExternalDisplay?] = [:]
    private static let watch: Void = CGDisplayRegisterReconfigurationCallback({ _, _, _ in ExternalDisplay.found = [:] }, nil) == .success ? () : ()

    /// `nil` if the monitor does not answer or the Mac has no way to talk to it.
    static func find(_ id: CGDirectDisplayID) -> ExternalDisplay? {
        _ = watch
        if let known = found[id] { return known }
        let new = service(for: id).map(ExternalDisplay.init)
        let answers = new?.ask() != nil
        found[id] = .some(answers ? new : nil)
        return answers ? new : nil
    }
    /// The connection sits right behind the screen in the list of all hardware.
    private static func service(for id: CGDirectDisplayID) -> CFTypeRef? {
        let display = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_NOW)
        guard let describe = function("CoreDisplay_DisplayCreateInfoDictionary", (@convention(c) (UInt32) -> Unmanaged<CFDictionary>?).self, in: display),
              let create = function("IOAVServiceCreateWithService", (@convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?).self),
              let location = (describe(id)?.takeRetainedValue() as? [String: Any])?["IODisplayLocation"] as? String else { return nil }
        var all = io_iterator_t()
        guard IORegistryEntryCreateIterator(IORegistryGetRootEntry(kIOMainPortDefault), kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &all) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(all) }
        var isBehindScreen = false
        while case let entry = IOIteratorNext(all), entry != 0 {
            defer { IOObjectRelease(entry) }
            if !isBehindScreen {
                var path = [CChar](repeating: 0, count: 512)
                IORegistryEntryGetPath(entry, kIOServicePlane, &path)
                isBehindScreen = String(cString: path) == location
                continue
            }
            var name = [CChar](repeating: 0, count: 128)
            IORegistryEntryGetName(entry, &name)
            guard String(cString: name) == "DCPAVServiceProxy" else { continue }
            let place = IORegistryEntrySearchCFProperty(entry, kIOServicePlane, "Location" as CFString, kCFAllocatorDefault, IOOptionBits(kIORegistryIterateRecursively)) as? String
            return place == "External" ? create(kCFAllocatorDefault, entry)?.takeRetainedValue() : nil
        }
        return nil
    }

    // MARK: Talking

    private func send(_ message: [UInt8]) -> Bool {
        guard let write = Self.function("IOAVServiceWriteI2C", Transfer.self) else { return false }
        var m = message
        return write(service, DDC.monitor, DDC.computer, &m, UInt32(m.count)) == KERN_SUCCESS
    }
    /// Some monitors only answer the second time.
    func ask() -> Double? {
        guard let read = Self.function("IOAVServiceReadI2C", Transfer.self) else { return nil }
        for _ in 0..<3 {
            guard send(DDC.read(DDC.brightness)) else { return nil }
            usleep(50_000)
            var answer = [UInt8](repeating: 0, count: DDC.answerLength)
            if read(service, DDC.monitor, DDC.computer, &answer, UInt32(answer.count)) == KERN_SUCCESS, let r = DDC.parse(answer, for: DDC.brightness) {
                lock.withLock { maximum = r.maximum; known = (r.value / r.maximum, ProcessInfo.processInfo.systemUptime) }
                return r.value / r.maximum
            }
            usleep(20_000)
        }
        return nil
    }
    /// What Kanten has set itself in the last minute is still true, so there is no need to wait for the monitor.
    func read() -> Double? {
        if let k = lock.withLock({ known }), ProcessInfo.processInfo.systemUptime - k.time < 60 { return k.value }
        return ask()
    }
    /// Only the latest value counts, everything in between is skipped.
    func set(_ value: Double) {
        let isBusy = lock.withLock {
            defer { wanted = value; known = (value, ProcessInfo.processInfo.systemUptime) }
            return wanted != nil
        }
        guard !isBusy else { return }
        queue.async { [self] in
            while let (next, top) = lock.withLock({ wanted.map { ($0, maximum) } }) {
                _ = send(DDC.write(DDC.brightness, UInt16((next * top).rounded())))
                usleep(50_000)
                lock.withLock { if wanted == next { wanted = nil } }
            }
        }
    }
}
