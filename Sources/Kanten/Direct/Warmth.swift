import Foundation

/// How warm Night Shift makes the display. All the way down turns it off.
final class Warmth: Adjustable {
    private let client: NSObject?
    var hint: String { tr("Night Shift does not work on this Mac", "Night Shift geht auf diesem Mac nicht") }

    init() {
        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
        client = (NSClassFromString("CBBlueLightClient") as? NSObject.Type)?.init()
    }
    private func method<T>(_ name: String, _ type: T.Type) -> (NSObject, Selector, T)? {
        let s = NSSelectorFromString(name)
        guard let client, client.responds(to: s) else { return nil }
        return (client, s, unsafeBitCast(client.method(for: s), to: type))
    }
    /// The answer begins with two truth values: active right now, switched on.
    var isOn: Bool? {
        guard let (c, s, f) = method("getBlueLightStatus:", (@convention(c) (NSObject, Selector, UnsafeMutableRawPointer) -> Bool).self) else { return nil }
        var status = [UInt8](repeating: 0, count: 128)
        return f(c, s, &status) ? status[1] != 0 : nil
    }
    var strength: Double? {
        guard let (c, s, f) = method("getStrength:", (@convention(c) (NSObject, Selector, UnsafeMutablePointer<Float>) -> Bool).self) else { return nil }
        var value: Float = 0
        return f(c, s, &value) ? Double(value) : nil
    }
    func setStrength(_ value: Double) {
        guard let (c, s, f) = method("setStrength:commit:", (@convention(c) (NSObject, Selector, Float, Bool) -> Bool).self) else { return }
        _ = f(c, s, Float(value), true)
    }
    func turn(on: Bool) {
        guard isOn != on, let (c, s, f) = method("setEnabled:", (@convention(c) (NSObject, Selector, Bool) -> Bool).self) else { return }
        _ = f(c, s, on)
    }

    func read() -> Double? { isOn.flatMap { $0 ? strength : 0 } }
    func set(_ value: Double) {
        if value > 0 { setStrength(value) }
        turn(on: value > 0)
    }
}
