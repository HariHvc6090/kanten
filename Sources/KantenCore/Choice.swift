import Foundation

/// Goes through a list step by step. It starts at the first entry, and the first step decides which direction is forward.
public struct Choice: Equatable, Sendable {
    /// Entries for the way from edge to edge.
    static let stepsPerSwipe = 14.0
    public let count: Int
    public private(set) var index = 0
    private var way = 0.0, direction = 0.0

    public init(count: Int) { self.count = max(1, count) }

    /// Returns `true` if another entry is selected now.
    public mutating func move(by fraction: Double) -> Bool {
        guard fraction.isFinite else { return false }
        way += fraction * Self.stepsPerSwipe
        if direction == 0 {
            guard abs(way) >= 1 else { return false }
            direction = way > 0 ? 1 : -1
        }
        // Nothing is remembered beyond the ends, so it reacts at once when the finger turns around.
        way = direction * min(Double(count - 1), max(0, way * direction))
        // Only after a whole step, so a trembling finger does not jump back and forth.
        let distance = way * direction - Double(index), slack = 1e-9
        let steps = Int((distance + (distance > 0 ? slack : -slack)).rounded(.towardZero))
        index += steps
        return steps != 0
    }
}
