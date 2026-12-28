import CoreFoundation
import Foundation

/// Drives the haptic motor in the trackpad directly.
///
/// Apple's official way (NSHapticFeedbackManager) could not be felt from a menu bar app.
final class HapticMotor {
    private let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    private var motor: CFTypeRef?

    /// Number 3, 4 or 6. Returns whether the motor accepted the click.
    func fire(_ number: Int32) -> Bool {
        if motor == nil { motor = open() }
        guard let motor, let f = function("MTActuatorActuate", (@convention(c) (CFTypeRef, Int32, UInt32, Float, Float) -> Int32).self) else { return false }
        if f(motor, number, 0, 0, 2) == 0 { return true }
        self.motor = nil  // no longer valid after sleep, the next click opens it again
        return false
    }
    private func function<T>(_ name: String, _ type: T.Type) -> T? {
        guard let lib, let pointer = dlsym(lib, name) else { return nil }
        return unsafeBitCast(pointer, to: type)
    }
    private func open() -> CFTypeRef? {
        guard let createList = function("MTDeviceCreateList", (@convention(c) () -> Unmanaged<CFArray>?).self),
              let isBuiltIn = function("MTDeviceIsBuiltIn", (@convention(c) (UnsafeRawPointer) -> Bool).self),
              let getID = function("MTDeviceGetDeviceID", (@convention(c) (UnsafeRawPointer, UnsafeMutablePointer<UInt64>) -> Int32).self),
              let create = function("MTActuatorCreateFromDeviceID", (@convention(c) (UInt64) -> Unmanaged<CFTypeRef>?).self),
              let start = function("MTActuatorOpen", (@convention(c) (CFTypeRef) -> Int32).self),
              let devices = createList()?.takeRetainedValue() else { return nil }
        for i in 0..<CFArrayGetCount(devices) {
            guard let d = CFArrayGetValueAtIndex(devices, i), isBuiltIn(d) else { continue }
            var id: UInt64 = 0
            guard getID(d, &id) == 0, let m = create(id)?.takeRetainedValue(), start(m) == 0 else { continue }
            return m
        }
        return nil
    }
}
