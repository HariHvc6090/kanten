import XCTest
@testable import KantenCore

final class TourTests: XCTestCase {
    func testStandardOrder() {
        var t = Tour(mapping: .standard)
        XCTAssertEqual(t.steps, [.edge(.top), .edge(.right), .edge(.left), .edge(.bottom), .corner(.topRight)])
        for step in t.steps {
            XCTAssertEqual(t.current, step)
            XCTAssertTrue(t.didUse(step))
        }
        XCTAssertTrue(t.isFinished)
    }
    func testAnyOrderCountsOnce() {
        var t = Tour(mapping: .standard)
        XCTAssertTrue(t.didUse(.edge(.left)))
        XCTAssertFalse(t.didUse(.edge(.left)))
        XCTAssertFalse(t.didUse(.corner(.bottomLeft)), "not part of the tour")
        XCTAssertEqual(t.current, .edge(.top))
        XCTAssertTrue(t.didUse(.edge(.top))); XCTAssertTrue(t.didUse(.edge(.right)))
        XCTAssertEqual(t.current, .edge(.bottom), "left has been tried already")
    }
    func testSkipsWhatIsOff() {
        var m = Mapping.standard
        m[.top] = .off; m[.topRight] = .nothing
        XCTAssertEqual(Tour(mapping: m).steps, [.edge(.right), .edge(.left), .edge(.bottom), .corner(.topLeft)])
        XCTAssertTrue(Tour(mapping: Mapping()).isFinished)
    }
}
