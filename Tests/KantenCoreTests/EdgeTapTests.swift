import XCTest
@testable import KantenCore

final class EdgeTapTests: XCTestCase {
    let geometry = SwipeRecognizer.Geometry(width: 130, height: 80)

    /// Taps in mm at the times given, each 80 ms long.
    func tap(_ places: [(Double, Double)], at times: [Double], active: Set<Spot>, palms: PalmGuard = .normal, size: Double = 9) -> [TapRecognizer.Message] {
        var r = TapRecognizer(geometry: geometry, active: active), all: [TapRecognizer.Message] = []
        r.palms = palms
        for (p, t) in zip(places, times) {
            if let m = r.process([Finger(id: 1, x: p.0 / 130, y: p.1 / 80, size: size)], time: t) { all.append(m) }
            if let m = r.process([], time: t + 0.08) { all.append(m) }
        }
        return all
    }
    let corners = Set(Corner.allCases.map(Spot.corner)), edges = Set(Edge.allCases.map(Spot.edge))

    func testEveryCorner() {
        for (corner, place) in [(Corner.topLeft, (4.0, 76.0)), (.topRight, (126, 76)), (.bottomLeft, (4, 4)), (.bottomRight, (126, 4))] {
            XCTAssertEqual(tap([place, place], at: [0, 0.2], active: corners), [.touched(.corner(corner)), .touched(.corner(corner)), .doubleTapped(.corner(corner))])
        }
    }
    func testEveryEdge() {
        for (edge, place) in [(Edge.top, (65.0, 78.0)), (.bottom, (65, 2)), (.left, (3, 40)), (.right, (127, 40))] {
            XCTAssertEqual(tap([place, place], at: [0, 0.2], active: edges).last, .doubleTapped(.edge(edge)))
        }
    }
    func testCornerWinsOverEdge() {
        XCTAssertEqual(tap([(126, 76), (126, 76)], at: [0, 0.2], active: corners.union(edges)).last, .doubleTapped(.corner(.topRight)))
        XCTAssertTrue(tap([(126, 76), (126, 76)], at: [0, 0.2], active: edges).isEmpty, "corner without an action")
    }
    func testNotADoubleTap() {
        XCTAssertFalse(tap([(3, 40), (3, 40)], at: [0, 0.6], active: edges).contains(.doubleTapped(.edge(.left))), "too slow")
        XCTAssertFalse(tap([(3, 40), (65, 78)], at: [0, 0.2], active: edges).contains(.doubleTapped(.edge(.top))), "two places")
        XCTAssertTrue(tap([(65, 40), (65, 40)], at: [0, 0.2], active: edges.union(corners)).isEmpty, "middle")
        XCTAssertTrue(tap([(3, 40), (3, 40)], at: [0, 0.2], active: edges, size: 25).isEmpty, "palm")
    }
    func testSwipeIsNoTap() {
        var r = TapRecognizer(geometry: geometry, active: edges)
        XCTAssertEqual(r.process([Finger(id: 1, x: 0.02, y: 0.4)], time: 0), .touched(.edge(.left)))
        XCTAssertEqual(r.process([Finger(id: 1, x: 0.02, y: 0.5)], time: 0.05), .released)
        XCTAssertNil(r.process([], time: 0.1))
    }
}
