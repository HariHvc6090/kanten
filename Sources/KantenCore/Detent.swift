import Foundation

/// Detents like on a rotary knob: reports every time the value reaches the next one.
///
/// After a click the next detent is a whole step away in both directions,
/// so a finger trembling on a detent does not click repeatedly.
public struct Detent: Equatable, Sendable {
    let step: Double
    private var last: Int

    public init(value: Double, step: Double = 0.05) {
        self.step = step
        last = Int((value / step).rounded())
    }

    public mutating func reached(_ value: Double) -> Bool {
        let position = value / step, slack = 1e-6
        if position >= Double(last + 1) - slack { last = Int((position + slack).rounded(.down)); return true }
        if position <= Double(last - 1) + slack { last = Int((position - slack).rounded(.up)); return true }
        return false
    }
}
