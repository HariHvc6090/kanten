import XCTest
@testable import KantenCore

final class DialTests: XCTestCase {
    let geometry = SwipeRecognizer.Geometry(width: 130, height: 80)

    private func finger(_ x: Double, _ y: Double, id: Int = 1) -> Finger { Finger(id: id, x: x / 130, y: y / 80, size: 9) }
    /// Swipes in mm within the time given.
    private func swipe(_ r: inout DialRecognizer, from: (Double, Double), to: (Double, Double), duration: Double = 0.2) -> [DialEvent] {
        (0...20).compactMap { i in
            let t = Double(i) / 20
            return r.process([finger(from.0 + (to.0 - from.0) * t, from.1 + (to.1 - from.1) * t)], time: t * duration)
        }
    }
    private func dial() -> DialRecognizer { var r = DialRecognizer(geometry: geometry); r.isOn = true; return r }
    /// Circles around the middle and returns the sum. Positive turns are clockwise.
    private func circle(_ r: inout DialRecognizer, turns: Double, radius: Double = 14, from time: Double = 1) -> Double {
        let steps = Int(abs(turns) * 90)
        return (0...steps).reduce(0) { sum, i in
            let angle = -Double(i) / Double(steps) * turns * 2 * .pi
            guard case .turned(let f, _) = r.process([finger(65 + radius * cos(angle), 40 + radius * sin(angle), id: 2)], time: time + Double(i) / 90) else { return sum }
            return sum + f
        }
    }

    func testBeginsInEveryCorner() {
        for (corner, from, to) in [(Corner.bottomLeft, (3.0, 3.0), (20.0, 20.0)), (.bottomRight, (127, 3), (110, 20)), (.topLeft, (3, 77), (20, 60)), (.topRight, (127, 77), (110, 60))] {
            var r = dial()
            XCTAssertEqual(swipe(&r, from: from, to: to), [.began(corner)])
        }
    }
    func testEverythingElseStaysNormal() {
        for (from, to, duration, why) in [((3.0, 3.0), (60.0, 3.0), 0.2, "along the edge"), ((3, 3), (20, 20), 1.5, "slow pointer movement"), ((40, 40), (60, 60), 0.2, "from the middle"), ((3, 40), (20, 60), 0.2, "from an edge")] {
            var r = dial()
            XCTAssertTrue(swipe(&r, from: from, to: to, duration: duration).isEmpty, why)
        }
        var off = DialRecognizer(geometry: geometry)
        XCTAssertTrue(swipe(&off, from: (3, 3), to: (20, 20)).isEmpty)
    }
    func testCirclesInBothDirectionsAndSizes() {
        for radius in [8.0, 14, 25] {
            var r = dial()
            _ = swipe(&r, from: (3, 3), to: (20, 20)); _ = r.process([], time: 0.3)
            XCTAssertEqual(circle(&r, turns: 1, radius: radius), 0.5, accuracy: 0.05, "radius \(radius)")
            _ = r.process([], time: 2.5)
            XCTAssertEqual(circle(&r, turns: -1, radius: radius, from: 3), -0.5, accuracy: 0.05)
        }
    }
    func testStraightLinesTurnNothing() {
        var r = dial()
        _ = swipe(&r, from: (3, 3), to: (20, 20)); _ = r.process([], time: 0.3)
        XCTAssertTrue(swipe(&r, from: (30, 40), to: (90, 40)).isEmpty)
        XCTAssertTrue(swipe(&r, from: (90, 40), to: (30, 40)).isEmpty, "turning around")
    }
    func testEnds() {
        var r = dial()
        _ = swipe(&r, from: (3, 3), to: (20, 20)); _ = r.process([], time: 0.3)
        XCTAssertNil(r.expire(1))
        XCTAssertEqual(r.expire(3), .ended)
        XCTAssertFalse(r.isActive)
        XCTAssertNil(r.expire(9))
        _ = swipe(&r, from: (3, 3), to: (20, 20)); _ = r.process([], time: 0.3)
        XCTAssertEqual(r.process([finger(40, 40), finger(60, 40, id: 2)], time: 0.5), .ended, "two fingers")
    }
}
