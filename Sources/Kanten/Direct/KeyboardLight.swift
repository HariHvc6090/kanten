import Foundation

/// Backlight of the built-in keyboard.
final class KeyboardLight: Adjustable {
    private let client: NSObject?
    private let keyboard: UInt64?

    init() {
        _ = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW)
        client = (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
        let getIDs = NSSelectorFromString("copyKeyboardBacklightIDs")
        if let client, client.responds(to: getIDs) {
            keyboard = (client.perform(getIDs)?.takeRetainedValue() as? [NSNumber])?.first?.uint64Value
        } else { keyboard = nil }
    }
    private func method<T>(_ name: String, _ type: T.Type) -> (NSObject, Selector, UInt64, T)? {
        let s = NSSelectorFromString(name)
        guard let client, let keyboard, client.responds(to: s) else { return nil }
        return (client, s, keyboard, unsafeBitCast(client.method(for: s), to: type))
    }
    /// macOS turns the light off by itself in bright surroundings, then turning it up does not help.
    var isSuppressed: Bool {
        guard let (c, s, k, f) = method("isBacklightSuppressedOnKeyboard:", (@convention(c) (NSObject, Selector, UInt64) -> Bool).self) else { return false }
        return f(c, s, k)
    }
    var hint: String { tr("No keyboard light found", "Kein Tastaturlicht gefunden") }
    func read() -> Double? {
        guard let (c, s, k, f) = method("brightnessForKeyboard:", (@convention(c) (NSObject, Selector, UInt64) -> Float).self) else { return nil }
        return Double(f(c, s, k))
    }
    func set(_ value: Double) {
        guard let (c, s, k, f) = method("setBrightness:forKeyboard:", (@convention(c) (NSObject, Selector, Float, UInt64) -> Bool).self) else { return }
        _ = f(c, s, Float(value), k)
    }
}
