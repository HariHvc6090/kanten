import CoreGraphics

/// Scrolls what is under the pointer, like a scroll bar: finger down, further down in the document.
struct Scroller {
    /// Points for the way from edge to edge.
    static let length = 2400.0
    private var rest = 0.0

    mutating func move(by fraction: Double, isHorizontal: Bool) {
        // Macs only scroll whole points. What is left over counts next time, otherwise a slow finger would do nothing.
        rest += fraction * Self.length
        let points = rest.rounded(.towardZero)
        guard points != 0 else { return }
        rest -= points
        let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                        wheel1: isHorizontal ? 0 : Int32(points), wheel2: isHorizontal ? Int32(-points) : 0, wheel3: 0)
        e?.flags = []  // with ⇧ held it would scroll sideways
        e?.post(tap: .cgSessionEventTap)
    }
}
