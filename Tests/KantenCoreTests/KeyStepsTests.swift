import XCTest
@testable import KantenCore

final class KeyStepsTests: XCTestCase {
    /// Sum of all key presses in 1/64.
    private func press(_ s: inout KeySteps) -> (sum: Int, count: Int) {
        var sum = 0, count = 0
        while let p = s.next() { sum += (p.up ? 1 : -1) * (p.coarse ? 4 : 1); count += 1 }
        return (sum, count)
    }
    func testSlowFullSwipeGoesFromDarkToBright() {
        var s = KeySteps(), sum = 0, coarse = 0
        for _ in 0..<200 {
            s.move(by: 1.0 / 200)
            while let p = s.next() { sum += p.up ? 1 : -1; if p.coarse { coarse += 1 } }
        }
        XCTAssertEqual(sum, 64)
        XCTAssertEqual(coarse, 0, "slow swipes only use fine steps")
    }
    func testFastSwipeUsesCoarseStepsAndStillLandsExactly() {
        var s = KeySteps()
        s.move(by: 1)
        let (sum, count) = press(&s)
        XCTAssertEqual(sum, 64)
        XCTAssertLessThan(count, 24)
    }
    func testTurningAroundCancelsPendingSteps() {
        var s = KeySteps()
        s.move(by: 0.5); s.move(by: -0.5)
        XCTAssertNil(s.next())
        s.move(by: -0.25)
        XCTAssertEqual(press(&s).sum, -16)
    }
    func testNeverMoreThanOneFullRangePending() {
        var s = KeySteps()
        for _ in 0..<10 { s.move(by: 1) }
        XCTAssertEqual(s.pending, 64)
        s.move(by: .nan)
        XCTAssertEqual(s.pending, 64)
    }
    func testCounterFullSwipe() {
        var c = StepCounter(), sum = 0
        for _ in 0..<300 { sum += c.move(by: 1.0 / 300) }
        XCTAssertEqual(sum, 24)
        for _ in 0..<300 { sum += c.move(by: -1.0 / 300) }
        XCTAssertEqual(sum, 0)
    }
    func testCounterDoesNotTremble() {
        var c = StepCounter()
        XCTAssertEqual(c.move(by: 1.01 / 24), 1)
        for _ in 0..<20 {
            XCTAssertEqual(c.move(by: -0.05 / 24), 0)
            XCTAssertEqual(c.move(by: 0.05 / 24), 0)
        }
    }
}
