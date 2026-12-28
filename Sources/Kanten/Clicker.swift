import Foundation

/// Decides when the trackpad clicks. The click itself comes from the `HapticMotor`.
final class Clicker {
    enum Strength: String, CaseIterable {
        case off, light, medium, strong
        var name: String { [.off: tr("Off", "Aus"), .light: tr("Light", "Leicht"), .medium: tr("Medium", "Mittel"), .strong: tr("Strong", "Kräftig")][self]! }
        /// Number of the click in the trackpad.
        fileprivate var number: Int32? { [.light: 3, .medium: 4, .strong: 6][self] }
    }

    /// A click takes almost 4 ms, so never on the main thread.
    private let queue = DispatchQueue(label: "kanten.clicker", qos: .userInteractive)
    private let motor = HapticMotor()
    private var last = 0.0

    /// One click at a detent. Closer than every 25 ms it blurs into a hum, then it is skipped.
    func click(_ strength: Strength = Preferences.shared.clickStrength) {
        guard let number = strength.number else { return }
        queue.async { [self] in
            let now = ProcessInfo.processInfo.systemUptime
            guard now - last >= 0.025 else { return }
            last = now
            _ = motor.fire(number)
        }
    }

    /// Double click at the end of the range, never skipped.
    func clickAtEnd(_ strength: Strength = Preferences.shared.clickStrength) {
        guard let number = strength.number else { return }
        queue.async { [self] in
            _ = motor.fire(number)
            usleep(55_000)
            _ = motor.fire(number)
            last = ProcessInfo.processInfo.systemUptime
        }
    }

    /// For the self-test: did the motor accept the click?
    func test(_ strength: Strength) -> Bool {
        queue.sync { strength.number.map { motor.fire($0) } ?? true }
    }
}
