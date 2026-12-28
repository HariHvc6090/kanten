import CoreGraphics
import Foundation
import KantenCore

/// Fingers on the built-in trackpad, read through Apple's private MultitouchSupport.
///
/// This needs no permission in System Settings.
final class FingerSource {
    /// Arrives on a thread of its own.
    var onFingers: (([Finger], Double) -> Void)?
    /// Width and height in mm.
    var onSize: ((Double, Double) -> Void)?

    /// Frames keep coming as long as a finger is down. After this many seconds without one, the connection is lost.
    static let longestSilence = 2.0

    private typealias Callback = @convention(c) (UnsafeMutableRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32
    private static weak var current: FingerSource?
    private let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    private var list: CFArray?
    private var device: UnsafeMutableRawPointer?

    private func function<T>(_ name: String, _ type: T.Type) -> T? {
        guard let lib, let pointer = dlsym(lib, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }

    /// Returns `false` if no built-in trackpad was found.
    @discardableResult
    func start() -> Bool {
        stop()
        guard let createList = function("MTDeviceCreateList", (@convention(c) () -> Unmanaged<CFArray>?).self),
              let isBuiltIn = function("MTDeviceIsBuiltIn", (@convention(c) (UnsafeMutableRawPointer) -> Bool).self),
              let register = function("MTRegisterContactFrameCallback", (@convention(c) (UnsafeMutableRawPointer, Callback) -> Void).self),
              let startDevice = function("MTDeviceStart", (@convention(c) (UnsafeMutableRawPointer, Int32) -> Int32).self),
              let devices = createList()?.takeRetainedValue() else { return false }
        for i in 0..<CFArrayGetCount(devices) {
            guard let raw = CFArrayGetValueAtIndex(devices, i) else { continue }
            let d = UnsafeMutableRawPointer(mutating: raw)
            guard isBuiltIn(d) else { continue }
            var width: Int32 = 0, height: Int32 = 0
            if let size = function("MTDeviceGetSensorSurfaceDimensions", (@convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32).self),
               size(d, &width, &height) == 0, width > 5000, height > 3000 {
                onSize?(Double(width) / 100, Double(height) / 100)
            }
            FingerSource.current = self
            register(d) { _, fingers, count, time, _ in
                FingerSource.current?.frame(fingers, Int(count), time)
                return 0
            }
            guard startDevice(d, 0) == 0 else { return false }
            list = devices
            device = d
            return true
        }
        return false
    }

    func stop() {
        guard let d = device else { return }
        device = nil
        if let stopDevice = function("MTDeviceStop", (@convention(c) (UnsafeMutableRawPointer) -> Int32).self) { _ = stopDevice(d) }
        list = nil
    }

    /// Layout of a finger (96 bytes): number @16, state @20, x @32, y @36, long and short axis in mm @60 and @64.
    private func frame(_ raw: UnsafeRawPointer?, _ count: Int, _ time: Double) {
        var fingers: [Finger] = []
        if let raw, count > 0, count <= 16 {
            for i in 0..<count {
                let f = raw + i * 96
                let state = f.load(fromByteOffset: 20, as: Int32.self)
                guard state == 3 || state == 4 else { continue }  // real contact only, no hovering
                let x = f.load(fromByteOffset: 32, as: Float.self), y = f.load(fromByteOffset: 36, as: Float.self)
                guard x.isFinite, y.isFinite, (0...1).contains(x), (0...1).contains(y) else { continue }
                let long = f.load(fromByteOffset: 60, as: Float.self), short = f.load(fromByteOffset: 64, as: Float.self)
                fingers.append(Finger(id: Int(f.load(fromByteOffset: 16, as: Int32.self)), x: Double(x), y: Double(y),
                                      size: long.isFinite ? Double(long) : 0, width: short.isFinite ? Double(short) : 0))
            }
        }
        onFingers?(fingers, time)
    }
}
