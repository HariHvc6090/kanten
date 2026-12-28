import CoreGraphics
import Foundation

/// Brightness of the display the pointer is on, also of external monitors. If that one cannot be controlled, the built-in display is used.
struct Display: Adjustable {
    /// At 0 the display would be black.
    static let minimum = 0.02
    var hint: String { tr("This display cannot be adjusted", "Display nicht regelbar") }
    private static let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)

    /// What can be controlled where the pointer is.
    private enum Target { case apple(CGDirectDisplayID), external(ExternalDisplay) }
    private var target: Target? {
        if let place = CGEvent(source: nil)?.location {
            var id = CGDirectDisplayID(0), n: UInt32 = 0
            if CGGetDisplaysWithPoint(place, 1, &id, &n) == .success, n > 0 {
                if isAdjustable(id) { return .apple(id) }
                if CGDisplayIsBuiltin(id) == 0, let monitor = ExternalDisplay.find(id) { return .external(monitor) }
            }
        }
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &n) == .success else { return nil }
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }.map(Target.apple)
    }
    private func isAdjustable(_ id: CGDirectDisplayID) -> Bool {
        guard let f = dlsym(Self.lib, "DisplayServicesCanChangeBrightness") else { return false }
        return unsafeBitCast(f, to: (@convention(c) (UInt32) -> Bool).self)(id)
    }
    func read() -> Double? {
        guard let target else { return nil }
        guard case .apple(let id) = target else { if case .external(let monitor) = target { return monitor.read() } else { return nil } }
        guard let f = dlsym(Self.lib, "DisplayServicesGetBrightness") else { return nil }
        var value: Float = 0
        let rc = unsafeBitCast(f, to: (@convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32).self)(id, &value)
        return rc == 0 ? Double(value) : nil
    }
    func set(_ value: Double) {
        guard let target else { return }
        guard case .apple(let id) = target else { if case .external(let monitor) = target { monitor.set(value) }; return }
        guard let f = dlsym(Self.lib, "DisplayServicesSetBrightness") else { return }
        _ = unsafeBitCast(f, to: (@convention(c) (UInt32, Float) -> Int32).self)(id, Float(max(Self.minimum, value)))
    }
}
