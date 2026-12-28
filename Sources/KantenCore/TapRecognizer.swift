import Foundation

/// Where somebody can double-tap.
public enum Spot: Hashable, Sendable {
    case corner(Corner)
    case edge(Edge)
}

/// Recognizes double taps in a corner or on an edge: two short, steady taps in the same place.
public struct TapRecognizer: Sendable {
    public enum Message: Equatable, Sendable {
        /// A finger landed in an assigned place. From now on a click must not get through.
        case touched(Spot)
        case doubleTapped(Spot)
        /// It was not a tap after all.
        case released
    }
    /// Size of a corner in mm.
    static let zone = 12.0
    static let wobble = 2.5
    static let maxDuration = 0.25
    static let maxPause = 0.35

    public var geometry: SwipeRecognizer.Geometry
    public var active: Set<Spot>
    public var palms = PalmGuard.normal
    private var down: (finger: Finger, time: Double, spot: Spot)?
    private var first: (spot: Spot, time: Double)?
    private var isBlocked = false

    public init(geometry: SwipeRecognizer.Geometry, active: Set<Spot> = Set(Corner.allCases.map(Spot.corner))) {
        self.geometry = geometry; self.active = active
    }

    public mutating func process(_ fingers: [Finger], time: Double, mayBegin: () -> Bool = { true }) -> Message? {
        if fingers.isEmpty {
            isBlocked = false
            guard let d = down else { return nil }
            down = nil
            guard time - d.time <= Self.maxDuration else { first = nil; return .released }
            if let f = first, f.spot == d.spot, d.time - f.time <= Self.maxPause {
                first = nil
                return .doubleTapped(d.spot)
            }
            first = (d.spot, time)
            return nil
        }
        if isBlocked { return nil }
        if let d = down {
            let f = fingers[0]
            let way = hypot((f.x - d.finger.x) * geometry.width, (f.y - d.finger.y) * geometry.height)
            if fingers.count == 1, f.id == d.finger.id, way <= Self.wobble, time - d.time <= Self.maxDuration { return nil }
            return block(report: true)
        }
        guard fingers.count == 1, !palms.isPalm(fingers[0]), let spot = spot(of: fingers[0]),
              active.contains(spot), mayBegin() else {
            return block(report: first != nil)
        }
        down = (fingers[0], time, spot)
        return .touched(spot)
    }

    private mutating func block(report: Bool) -> Message? {
        down = nil; first = nil; isBlocked = true
        return report ? .released : nil
    }
    /// A corner always wins, even if nothing is assigned to it.
    private func spot(of f: Finger) -> Spot? { corner(of: f).map(Spot.corner) ?? edge(of: f).map(Spot.edge) }
    private func edge(of f: Finger) -> Edge? {
        let x = f.x * geometry.width, y = f.y * geometry.height, strip = geometry.edgeWidth
        return y <= strip ? .bottom : y >= geometry.height - strip ? .top : x <= strip ? .left : x >= geometry.width - strip ? .right : nil
    }
    private func corner(of f: Finger) -> Corner? {
        let x = f.x * geometry.width, y = f.y * geometry.height
        let left = x <= Self.zone, right = x >= geometry.width - Self.zone
        let bottom = y <= Self.zone, top = y >= geometry.height - Self.zone
        switch (top, bottom, left, right) {
        case (true, _, true, _): return .topLeft
        case (true, _, _, true): return .topRight
        case (_, true, true, _): return .bottomLeft
        case (_, true, _, true): return .bottomRight
        default: return nil
        }
    }
}
