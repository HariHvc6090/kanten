import Foundation

public enum DialEvent: Equatable, Sendable {
    case began(Corner)
    /// Fraction of the full range, clockwise is positive.
    case turned(fraction: Double, time: Double)
    case ended
}

/// A short diagonal swipe out of a corner turns the trackpad into a dial. After that one finger circles anywhere on it.
///
/// It does not matter where the center of the circle is: what counts is how much the direction of the finger changes.
public struct DialRecognizer: Sendable {
    /// How close to both edges it has to begin, and how far it has to go, in mm.
    static let zone = 9.0, way = 14.0
    static let maxDuration = 0.45
    /// So long without movement, in seconds, and the trackpad is a trackpad again.
    public static let patience = 2.5
    /// The direction is measured over this many mm, shorter would only be trembling.
    static let segment = 1.5
    /// Whoever turns around changes direction by half a turn. That is no turning.
    static let sharpest = 1.3
    /// Circles for the full range.
    static let turns = 2.0

    private enum State: Sendable {
        case idle, blocked
        case waiting(start: Finger, corner: Corner, time: Double)
        case active(last: Finger?, heading: Double?, moved: Double)
    }
    public var geometry: SwipeRecognizer.Geometry
    public var isOn = false
    public var palms = PalmGuard.normal
    private var state = State.idle

    public init(geometry: SwipeRecognizer.Geometry) { self.geometry = geometry }
    public var isActive: Bool { if case .active = state { return true } else { return false } }

    public mutating func process(_ fingers: [Finger], time: Double, mayBegin: () -> Bool = { true }) -> DialEvent? {
        switch state {
        case .idle:
            guard let f = fingers.first else { return nil }
            guard isOn, fingers.count == 1, !palms.isPalm(f), let corner = corner(of: f), mayBegin() else { state = .blocked; return nil }
            state = .waiting(start: f, corner: corner, time: time)
            return nil
        case .blocked:
            if fingers.isEmpty { state = .idle }
            return nil
        case .waiting(let start, let corner, let began):
            guard let f = fingers.first else { state = .idle; return nil }
            guard fingers.count == 1, f.id == start.id, !palms.isPalm(f), time - began <= Self.maxDuration else { state = .blocked; return nil }
            let inX = (f.x - start.x) * geometry.width * (corner.isLeft ? 1 : -1), inY = (f.y - start.y) * geometry.height * (corner.isTop ? -1 : 1)
            guard hypot(inX, inY) >= Self.way else { return nil }
            guard inX > 0, inY > 0, (0.45...2.2).contains(inX / inY) else { state = .blocked; return nil }
            state = .active(last: f, heading: nil, moved: time)
            return .began(corner)
        case .active(let last, let heading, let moved):
            guard let f = fingers.first else { state = .active(last: nil, heading: nil, moved: moved); return nil }
            // Two fingers: back to normal at once.
            guard fingers.count == 1 else { state = .blocked; return .ended }
            guard let last, last.id == f.id else { state = .active(last: f, heading: nil, moved: time); return nil }
            let dx = (f.x - last.x) * geometry.width, dy = (f.y - last.y) * geometry.height
            guard hypot(dx, dy) >= Self.segment else { return nil }
            let new = atan2(dy, dx)
            state = .active(last: f, heading: new, moved: time)
            guard let heading else { return nil }
            let change = (new - heading).remainder(dividingBy: 2 * .pi)
            guard abs(change) > 1e-6, abs(change) <= Self.sharpest else { return nil }
            return .turned(fraction: -change / (2 * .pi) / Self.turns, time: time)
        }
    }
    /// To be asked regularly, because nothing arrives while no finger is down.
    public mutating func expire(_ time: Double) -> DialEvent? {
        guard case .active(let last, _, let moved) = state, time - moved > Self.patience else { return nil }
        state = last == nil ? .idle : .blocked
        return .ended
    }
    public mutating func cancel() -> DialEvent? {
        defer { state = .idle }
        return isActive ? .ended : nil
    }

    private func corner(of f: Finger) -> Corner? {
        let x = f.x * geometry.width, y = f.y * geometry.height
        let left = x <= Self.zone, right = x >= geometry.width - Self.zone, bottom = y <= Self.zone, top = y >= geometry.height - Self.zone
        guard left || right, top || bottom else { return nil }
        return top ? (left ? .topLeft : .topRight) : (left ? .bottomLeft : .bottomRight)
    }
}
