import Foundation

/// The four edges of the trackpad.
public enum Edge: String, CaseIterable, Sendable {
    case bottom, left, right, top

    /// Does the finger travel horizontally here (bottom, top) or vertically (left, right)?
    public var isHorizontal: Bool { self == .bottom || self == .top }
}

/// A finger on the trackpad. x and y go from 0 to 1, (0, 0) is bottom left.
public struct Finger: Equatable, Sendable {
    public var id: Int
    public var x: Double
    public var y: Double
    /// Length of the contact area in mm, 0 = unknown.
    public var size: Double
    /// Its short side in mm, 0 = unknown.
    public var width: Double

    public init(id: Int, x: Double, y: Double, size: Double = 0, width: Double = 0) {
        self.id = id; self.x = x; self.y = y; self.size = size; self.width = width
    }
}

public enum SwipeEvent: Equatable, Sendable {
    /// A finger rests on an edge, but it is not a swipe yet.
    case touched
    case began(Edge)
    /// Fraction of the full way: 1 = once from edge to edge. Right and up are positive.
    case moved(Edge, fraction: Double, time: Double)
    case ended(Edge)
}

/// Tells a swipe along the edge from ordinary pointer movement.
///
/// A swipe only counts if exactly one finger lands on an edge and then travels along it.
/// Everything else stays normal trackpad use until all fingers are lifted.
public struct SwipeRecognizer: Sendable {
    public struct Geometry: Equatable, Sendable {
        /// Size of the trackpad in mm.
        public var width: Double
        public var height: Double
        /// How wide the strip is in which a swipe may begin.
        public var edgeWidth: Double
        /// After this many mm along the edge it counts as a swipe.
        public var threshold: Double

        public init(width: Double, height: Double, edgeWidth: Double = 7, threshold: Double = 4) {
            self.width = width; self.height = height; self.edgeWidth = edgeWidth; self.threshold = threshold
        }
    }

    /// A finger never quite reaches the outermost millimetres, and recognition eats the first 4 mm.
    /// That is why 82 % of the length is enough for the full range.
    static let usableLength = 0.82
    /// How much longer than wide the movement has to be.
    static let straightness = 2.0

    private enum State: Equatable, Sendable {
        case idle
        case waiting(start: Finger, edges: [Edge])
        case active(edge: Edge, last: Finger)
        /// Normal trackpad use until all fingers are up.
        case blocked
    }

    public var geometry: Geometry
    public var allowed: Set<Edge>
    public var palms = PalmGuard.normal
    public var zone = StartZone.whole
    private var state: State = .idle

    public init(geometry: Geometry, allowed: Set<Edge> = Set(Edge.allCases)) {
        self.geometry = geometry; self.allowed = allowed
    }

    public var activeEdge: Edge? {
        if case .active(let edge, _) = state { return edge }
        return nil
    }

    /// `mayBegin` is only asked when a swipe is about to start
    /// (e.g. no, because the user just typed or the mouse button is down).
    public mutating func process(_ fingers: [Finger], time: Double, mayBegin: () -> Bool = { true }) -> SwipeEvent? {
        if fingers.isEmpty {
            defer { state = .idle }
            if case .active(let edge, _) = state { return .ended(edge) }
            return nil
        }
        switch state {
        case .blocked:
            return nil

        case .idle:
            guard fingers.count == 1, let start = fingers.first, !palms.isPalm(start) else {
                state = .blocked
                return nil
            }
            let edges = Edge.allCases.filter { allowed.contains($0) && distance(start, to: $0) <= geometry.edgeWidth && zone.contains(start, on: $0) }
            guard !edges.isEmpty, mayBegin() else {
                state = .blocked
                return nil
            }
            state = .waiting(start: start, edges: edges)
            return .touched

        case .waiting(let start, let edges):
            guard fingers.count == 1, let now = fingers.first, now.id == start.id, !palms.isPalm(now) else {
                state = .blocked
                return nil
            }
            let dx = (now.x - start.x) * geometry.width
            let dy = (now.y - start.y) * geometry.height
            guard max(abs(dx), abs(dy)) >= geometry.threshold else { return nil }
            // In a corner the direction decides which of the two edges is meant.
            let match = edges.first { edge in
                let along = abs(edge.isHorizontal ? dx : dy), across = abs(edge.isHorizontal ? dy : dx)
                return along >= geometry.threshold && along >= Self.straightness * across
            }
            guard let edge = match, mayBegin() else {
                state = .blocked
                return nil
            }
            state = .active(edge: edge, last: now)
            return .began(edge)

        case .active(let edge, let last):
            // A second finger means: normal scrolling or zooming. And sometimes a finger turns out to be a palm.
            guard fingers.count == 1, let now = fingers.first, now.id == last.id, !palms.isPalm(now, isSliding: true) else {
                state = .blocked
                return .ended(edge)
            }
            let way = edge.isHorizontal ? now.x - last.x : now.y - last.y
            guard way != 0 else { return nil }
            state = .active(edge: edge, last: now)
            return .moved(edge, fraction: way / Self.usableLength, time: time)
        }
    }

    /// Aborts, e.g. when the trackpad stops delivering data.
    public mutating func cancel() -> SwipeEvent? {
        // If no finger is down, the very next swipe may count again.
        defer { if state != .idle { state = .blocked } }
        if case .active(let edge, _) = state { return .ended(edge) }
        return nil
    }

    private func distance(_ finger: Finger, to edge: Edge) -> Double {
        switch edge {
        case .bottom: return finger.y * geometry.height
        case .top: return (1 - finger.y) * geometry.height
        case .left: return finger.x * geometry.width
        case .right: return (1 - finger.x) * geometry.width
        }
    }
}
