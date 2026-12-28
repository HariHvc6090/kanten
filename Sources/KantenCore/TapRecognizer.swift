import Foundation

/// Recognizes double taps in a corner: two short, steady taps in the same corner.
public struct TapRecognizer: Sendable {
    public enum Message: Equatable, Sendable {
        /// A finger landed in an assigned corner. From now on a click must not get through.
        case touched(Corner)
        case doubleTapped(Corner)
        /// It was not a tap after all.
        case released
    }
    /// Size of a corner in mm.
    static let zone = 12.0
    static let wobble = 2.5
    static let maxDuration = 0.25
    static let maxPause = 0.35

    public var geometry: SwipeRecognizer.Geometry
    public var active: Set<Corner>
    public var palms = PalmGuard.normal
    private var down: (finger: Finger, time: Double, corner: Corner)?
    private var first: (corner: Corner, time: Double)?
    private var isBlocked = false

    public init(geometry: SwipeRecognizer.Geometry, active: Set<Corner> = Set(Corner.allCases)) {
        self.geometry = geometry; self.active = active
    }

    public mutating func process(_ fingers: [Finger], time: Double, mayBegin: () -> Bool = { true }) -> Message? {
        if fingers.isEmpty {
            isBlocked = false
            guard let d = down else { return nil }
            down = nil
            guard time - d.time <= Self.maxDuration else { first = nil; return .released }
            if let f = first, f.corner == d.corner, d.time - f.time <= Self.maxPause {
                first = nil
                return .doubleTapped(d.corner)
            }
            first = (d.corner, time)
            return nil
        }
        if isBlocked { return nil }
        if let d = down {
            let f = fingers[0]
            let way = hypot((f.x - d.finger.x) * geometry.width, (f.y - d.finger.y) * geometry.height)
            if fingers.count == 1, f.id == d.finger.id, way <= Self.wobble, time - d.time <= Self.maxDuration { return nil }
            return block(report: true)
        }
        guard fingers.count == 1, !palms.isPalm(fingers[0]), let corner = corner(of: fingers[0]),
              active.contains(corner), mayBegin() else {
            return block(report: first != nil)
        }
        down = (fingers[0], time, corner)
        return .touched(corner)
    }

    private mutating func block(report: Bool) -> Message? {
        down = nil; first = nil; isBlocked = true
        return report ? .released : nil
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
