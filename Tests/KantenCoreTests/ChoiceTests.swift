import XCTest
@testable import KantenCore

final class ChoiceTests: XCTestCase {
    let step = 1 / Choice.stepsPerSwipe

    func testBothDirectionsAreForwardAtFirst() {
        for sign in [1.0, -1] {
            var c = Choice(count: 5)
            XCTAssertFalse(c.move(by: sign * step * 0.9))
            XCTAssertEqual(c.index, 0)
            XCTAssertTrue(c.move(by: sign * step * 0.2))
            XCTAssertEqual(c.index, 1)
            XCTAssertTrue(c.move(by: sign * step * 2))
            XCTAssertEqual(c.index, 3)
            XCTAssertTrue(c.move(by: -sign * step * 3.2))
            XCTAssertEqual(c.index, 0, "and back again")
        }
    }
    func testStopsAtTheEndAndTurnsAtOnce() {
        var c = Choice(count: 3)
        _ = c.move(by: 1)
        XCTAssertEqual(c.index, 2)
        XCTAssertFalse(c.move(by: 1))
        XCTAssertTrue(c.move(by: -step))
        XCTAssertEqual(c.index, 1)
    }
    func testTremblingFingerDoesNotFlicker() {
        var c = Choice(count: 9), changes = 0
        _ = c.move(by: step * 2)
        for i in 0..<40 where c.move(by: (i % 2 == 0 ? 1 : -1) * step * 0.4) { changes += 1 }
        XCTAssertEqual(changes, 0)
    }
    func testOneEntry() {
        var c = Choice(count: 1)
        XCTAssertFalse(c.move(by: 1))
        XCTAssertFalse(c.move(by: .nan))
        XCTAssertEqual(c.index, 0)
    }
}
