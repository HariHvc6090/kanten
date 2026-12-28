import Foundation

/// How strictly palms and typing are kept away from the edges.
public enum PalmGuard: String, CaseIterable, Sendable {
    case relaxed, normal, strong

    /// Longer contacts in mm are palms. A fingertip has about 9, a flat thumb up to 17.
    var maxSize: Double { [.relaxed: 24, .normal: 20, .strong: 15][self]! }
    /// So long after the last key press the hands still belong to the keyboard, in seconds.
    public var typingPause: Double { [.relaxed: 0.35, .normal: 0.6, .strong: 1.2][self]! }

    /// The edge of a hand is long and narrow, a fingertip almost round.
    static let maxRatio = 2.2, ratioFrom = 12.0
    /// A finger that is already sliding may flatten a little.
    static let slack = 3.0

    func isPalm(_ f: Finger, isSliding: Bool = false) -> Bool {
        if f.size > maxSize + (isSliding ? Self.slack : 0) { return true }
        return self != .relaxed && !isSliding && f.size > Self.ratioFrom && f.width > 0 && f.size / f.width > Self.maxRatio
    }
}

/// Where along an edge a swipe may begin.
public enum StartZone: String, CaseIterable, Sendable {
    case whole, middle, lowerQuarter

    func contains(_ f: Finger, on edge: Edge) -> Bool {
        switch self {
        case .whole: return true
        case .middle: return abs((edge.isHorizontal ? f.x : f.y) - 0.5) <= 0.3
        case .lowerQuarter: return edge.isHorizontal || f.y <= 0.25
        }
    }
}
