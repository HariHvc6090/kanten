import Foundation

/// Turns the way of the finger into single key presses.
///
/// Brightness keys only know two step sizes: 1/16, and 1/64 with ⇧⌥. The fine one is the default,
/// fast swipes use the coarse one, otherwise the display could not keep up with the finger.
public struct KeySteps: Equatable, Sendable {
    public struct Press: Equatable, Sendable {
        public let up: Bool
        public let coarse: Bool
    }
    public static let fineSteps = 64.0
    static let coarseStep = 4.0
    /// From this many pending fine steps on it is urgent.
    static let urgent = 8.0

    /// Not pressed yet, in fine steps.
    public private(set) var pending = 0.0
    public init() {}

    public mutating func move(by fraction: Double) {
        guard fraction.isFinite else { return }
        // It never takes more than once from dark to bright.
        pending = min(Self.fineSteps, max(-Self.fineSteps, pending + fraction * Self.fineSteps))
    }
    /// The next key press, `nil` once the finger is caught up with.
    public mutating func next() -> Press? {
        guard abs(pending) >= 1 - 1e-9 else { return nil }
        let up = pending > 0, coarse = abs(pending) >= Self.urgent
        pending -= (up ? 1 : -1) * (coarse ? Self.coarseStep : 1)
        return Press(up: up, coarse: coarse)
    }
}

/// Counts whole steps for everything that is done with key presses.
public struct StepCounter: Equatable, Sendable {
    /// Key presses for the way from edge to edge.
    let stepsPerSwipe: Double
    private var way = 0.0
    public private(set) var count = 0
    public init(stepsPerSwipe: Double = 24) { self.stepsPerSwipe = stepsPerSwipe }

    /// How many steps are added now, backwards is negative.
    public mutating func move(by fraction: Double) -> Int {
        guard fraction.isFinite else { return 0 }
        way += fraction * stepsPerSwipe
        // Only after a whole step, so a trembling finger does not jump back and forth.
        let new = Int((way - Double(count) + (way >= Double(count) ? 1e-9 : -1e-9)).rounded(.towardZero))
        count += new
        return new
    }
}
