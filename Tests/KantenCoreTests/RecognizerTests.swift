import XCTest
@testable import KantenCore

final class SwipeRecognizerTests: XCTestCase {
    let geometry = SwipeRecognizer.Geometry(width: 130, height: 80)

    /// Plays a path in mm and collects all events.
    func swipe(_ from: (Double, Double), _ to: (Double, Double), steps: Int = 60, lift: Bool = true,
               allowed: Set<Edge> = Set(Edge.allCases), size: Double = 9, width: Double = 0, palms: PalmGuard = .normal, zone: StartZone = .whole,
               mayBegin: Bool = true) -> [SwipeEvent] {
        var r = SwipeRecognizer(geometry: geometry, allowed: allowed)
        r.palms = palms; r.zone = zone
        var all: [SwipeEvent] = []
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let f = Finger(id: 1, x: (from.0 + (to.0 - from.0) * t) / 130, y: (from.1 + (to.1 - from.1) * t) / 80, size: size, width: width)
            if let e = r.process([f], time: t, mayBegin: { mayBegin }) { all.append(e) }
        }
        if lift, let e = r.process([], time: 2) { all.append(e) }
        return all
    }
    func total(_ events: [SwipeEvent]) -> Double {
        events.reduce(0) { if case .moved(_, let f, _) = $1 { return $0 + f } else { return $0 } }
    }
    func edge(_ events: [SwipeEvent]) -> Edge? {
        for e in events { if case .began(let edge) = e { return edge } }
        return nil
    }

    func testEveryEdgeInBothDirections() {
        let paths: [(Edge, (Double, Double), (Double, Double), Double)] = [
            (.bottom, (30, 3), (100, 3), 1), (.bottom, (100, 3), (30, 3), -1),
            (.top, (30, 77), (100, 77), 1), (.top, (100, 77), (30, 77), -1),
            (.left, (3, 15), (3, 65), 1), (.left, (3, 65), (3, 15), -1),
            (.right, (127, 15), (127, 65), 1), (.right, (127, 65), (127, 15), -1),
        ]
        for (expected, from, to, sign) in paths {
            let e = swipe(from, to)
            XCTAssertEqual(edge(e), expected)
            XCTAssertGreaterThan(total(e) * sign, 0.4, "\(expected)")
            XCTAssertEqual(e.last, .ended(expected))
        }
    }
    func testEdgeToEdgeIsTheFullRange() {
        XCTAssertGreaterThanOrEqual(total(swipe((6, 3), (124, 3))), 1)
        XCTAssertGreaterThanOrEqual(total(swipe((3, 4), (3, 76))), 0.99)
    }
    func testMiddleStaysNormalPointer() { XCTAssertTrue(swipe((60, 40), (100, 40)).isEmpty) }
    func testFromMiddleToEdgeStaysNormal() { XCTAssertTrue(swipe((60, 40), (128, 40)).isEmpty) }
    func testFromEdgeInwardsStaysNormal() {
        XCTAssertNil(edge(swipe((3, 40), (60, 40))))
        XCTAssertNil(edge(swipe((60, 3), (60, 60))))
        XCTAssertNil(edge(swipe((60, 3), (90, 33))), "diagonal")
    }
    func testShortTapTriggersNothing() { XCTAssertNil(edge(swipe((60, 3), (62, 3)))) }
    func testDirectionDecidesInACorner() {
        XCTAssertEqual(edge(swipe((3, 3), (80, 3))), .bottom)
        XCTAssertEqual(edge(swipe((3, 3), (3, 60))), .left)
        XCTAssertEqual(edge(swipe((127, 77), (127, 20))), .right)
        XCTAssertEqual(edge(swipe((127, 77), (40, 77))), .top)
    }
    func testDisabledEdge() { XCTAssertTrue(swipe((30, 3), (100, 3), allowed: [.top]).isEmpty) }
    func testPalm() { XCTAssertTrue(swipe((30, 3), (100, 3), size: 30).isEmpty) }
    func testFlatThumbDependsOnTheGuard() {
        for (guardian, works) in [(PalmGuard.relaxed, true), (.normal, true), (.strong, false)] {
            XCTAssertEqual(edge(swipe((30, 3), (100, 3), size: 17, palms: guardian)) != nil, works, "\(guardian)")
        }
    }
    func testLongAndNarrowIsTheEdgeOfAHand() {
        XCTAssertNil(edge(swipe((3, 20), (3, 60), size: 16, width: 6)))
        XCTAssertNotNil(edge(swipe((3, 20), (3, 60), size: 16, width: 10)), "thumb")
        XCTAssertNotNil(edge(swipe((3, 20), (3, 60), size: 16, width: 6, palms: .relaxed)))
    }
    func testFingerThatBecomesAPalmEndsTheSwipe() {
        var r = SwipeRecognizer(geometry: geometry)
        for i in 0..<20 { _ = r.process([Finger(id: 1, x: 0.3 + Double(i) / 100, y: 0.03, size: 9)], time: Double(i)) }
        XCTAssertEqual(r.activeEdge, .bottom)
        XCTAssertNotEqual(r.process([Finger(id: 1, x: 0.51, y: 0.03, size: 21)], time: 21), .ended(.bottom), "a little flatter is fine")
        XCTAssertEqual(r.process([Finger(id: 1, x: 0.52, y: 0.03, size: 28)], time: 22), .ended(.bottom))
        XCTAssertNil(r.process([Finger(id: 1, x: 0.6, y: 0.03, size: 9)], time: 23), "blocked until everything is lifted")
    }
    func testStartZones() {
        XCTAssertEqual(edge(swipe((60, 3), (100, 3), zone: .middle)), .bottom)
        XCTAssertNil(edge(swipe((10, 3), (100, 3), zone: .middle)))
        XCTAssertEqual(edge(swipe((3, 15), (3, 60), zone: .lowerQuarter)), .left)
        XCTAssertNil(edge(swipe((3, 40), (3, 70), zone: .lowerQuarter)))
        XCTAssertEqual(edge(swipe((30, 77), (100, 77), zone: .lowerQuarter)), .top, "only limits the sides")
    }
    func testBlockedAfterTyping() { XCTAssertTrue(swipe((30, 3), (100, 3), mayBegin: false).isEmpty) }

    func testTwoFingersAreNormalScrolling() {
        var r = SwipeRecognizer(geometry: geometry)
        for i in 0..<40 {
            let y = 0.2 + Double(i) / 100
            XCTAssertNil(r.process([Finger(id: 1, x: 0.02, y: y), Finger(id: 2, x: 0.2, y: y)], time: Double(i)))
        }
    }
    func testRestingThumbAndIndexFinger() {
        var r = SwipeRecognizer(geometry: geometry)
        XCTAssertEqual(r.process([Finger(id: 1, x: 0.5, y: 0.03)], time: 0), .touched)
        for i in 0..<40 {
            XCTAssertNil(r.process([Finger(id: 1, x: 0.5, y: 0.03), Finger(id: 2, x: 0.3 + Double(i) / 100, y: 0.5)], time: Double(i)))
        }
        // Index finger up, thumb slips: stays blocked until everything is up.
        XCTAssertNil(r.process([Finger(id: 1, x: 0.9, y: 0.03)], time: 50))
    }
    func testSecondFingerEndsTheSwipe() {
        var r = SwipeRecognizer(geometry: geometry)
        _ = r.process([Finger(id: 1, x: 0.3, y: 0.03)], time: 0)
        XCTAssertEqual(r.process([Finger(id: 1, x: 0.4, y: 0.03)], time: 1), .began(.bottom))
        XCTAssertEqual(r.process([Finger(id: 1, x: 0.4, y: 0.03), Finger(id: 2, x: 0.6, y: 0.4)], time: 2), .ended(.bottom))
        XCTAssertNil(r.process([Finger(id: 1, x: 0.6, y: 0.03)], time: 3))
        XCTAssertNil(r.process([], time: 4))
        XCTAssertEqual(r.process([Finger(id: 3, x: 0.3, y: 0.03)], time: 5), .touched)
    }
    func testCancel() {
        var r = SwipeRecognizer(geometry: geometry)
        _ = r.process([Finger(id: 1, x: 0.3, y: 0.03)], time: 0)
        _ = r.process([Finger(id: 1, x: 0.4, y: 0.03)], time: 1)
        XCTAssertEqual(r.cancel(), .ended(.bottom))
        XCTAssertNil(r.cancel())
    }
    func testNextSwipeCountsAfterCancelWithoutFinger() {
        var r = SwipeRecognizer(geometry: geometry)
        XCTAssertNil(r.cancel())
        XCTAssertEqual(r.process([Finger(id: 1, x: 0.3, y: 0.03)], time: 0), .touched)
    }
}

final class DetentTests: XCTestCase {
    func clicks(_ values: [Double], from: Double) -> Int {
        var d = Detent(value: from)
        return values.filter { d.reached($0) }.count
    }
    func testFullRangeClicksTwentyTimes() {
        let up = (0...1000).map { Double($0) / 1000 }
        XCTAssertEqual(clicks(up, from: 0), 20)
        XCTAssertEqual(clicks(up.reversed(), from: 1), 20)
        XCTAssertEqual(clicks(up.map { -$0 }, from: 0), 20, "scrubbing back, the way turns negative")
    }
    func testTremblingOnADetentClicksOnce() {
        XCTAssertEqual(clicks((0..<100).map { 0.55 + ($0 % 2 == 0 ? 0.004 : -0.004) }, from: 0.5), 1)
    }
    func testTurningAroundClicksAtThePreviousDetent() {
        XCTAssertEqual(clicks([0.52, 0.551, 0.53, 0.51, 0.499], from: 0.5), 2)
    }
    func testFastJumpClicksOnce() { XCTAssertEqual(clicks([0.9], from: 0.1), 1) }
}

final class ValueTests: XCTestCase {
    func testLevelStaysInRangeAndTurnsAroundAtOnce() {
        var l = Level(value: 0.9)
        XCTAssertTrue(l.move(by: 0.5)); XCTAssertEqual(l.value, 1)
        XCTAssertFalse(l.move(by: 0.5), "the end is reported only once")
        l.move(by: -0.1); XCTAssertEqual(l.value, 0.9, accuracy: 1e-9)
    }
    func testDisplayNeverTurnsBlack() {
        var l = Level(value: 0.5, minimum: 0.02)
        XCTAssertTrue(l.move(by: -3)); XCTAssertEqual(l.value, 0.02)
    }
    func testSongFromStartToEnd() {
        var s = Scrubber(position: 0, duration: 200)!
        s.move(by: 0.5, time: 0); XCTAssertEqual(s.position, 100, accuracy: 1e-9)
        XCTAssertTrue(s.move(by: 0.6, time: 1)); XCTAssertEqual(s.position, 200)
        XCTAssertTrue(s.move(by: -2, time: 2)); XCTAssertEqual(s.position, 0)
    }
    func testSlowFingerIsFinerInAMovie() {
        func way(seconds: Double) -> Double {
            var s = Scrubber(position: 0, duration: 7200)!
            for i in 0...50 { s.move(by: 0.002, time: seconds * Double(i) / 50) }
            return s.position
        }
        XCTAssertGreaterThan(way(seconds: 0.1), 700)
        XCTAssertLessThan(way(seconds: 3), 130)
    }
    func testNotScrubbable() {
        XCTAssertNil(Scrubber(position: 0, duration: 0))
        XCTAssertNil(Scrubber(position: 0, duration: .infinity))
        XCTAssertNil(Scrubber(position: .nan, duration: 100))
    }
    func testTimecode() {
        XCTAssertEqual(timecode(65), "1:05"); XCTAssertEqual(timecode(3725), "1:02:05")
        XCTAssertEqual(timecode(-3), "0:00"); XCTAssertEqual(timecode(.nan), "0:00")
    }
}
