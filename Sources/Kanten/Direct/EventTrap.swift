import CoreGraphics
import Foundation

/// For the self-test: catches the keys and scrolling Kanten sends before they reach an app.
final class EventTrap {
    private(set) var keys: [(code: Int, flags: CGEventFlags)] = []
    private(set) var scrolled = (x: 0.0, y: 0.0)
    private var tap: CFMachPort?

    /// Fails without the permission "Accessibility".
    init?() {
        let mask = [CGEventType.keyDown, .keyUp, .scrollWheel].reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, me in
            // Only what this process sends, everything else belongs to the person at the keyboard.
            guard let me, event.getIntegerValueField(.eventSourceUnixProcessID) == Int64(getpid()) else { return Unmanaged.passUnretained(event) }
            Unmanaged<EventTrap>.fromOpaque(me).takeUnretainedValue().add(type, event)
            return nil
        }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    }
    private func add(_ type: CGEventType, _ event: CGEvent) {
        if type == .keyDown { keys.append((Int(event.getIntegerValueField(.keyboardEventKeycode)), event.flags)) }
        if type == .scrollWheel {
            scrolled.y += event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
            scrolled.x += event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2)
        }
    }
    func clear() { keys = []; scrolled = (0, 0) }
    func stop() { if let tap { CFMachPortInvalidate(tap) }; tap = nil }
}
