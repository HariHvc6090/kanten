import XCTest
@testable import KantenCore

final class DDCTests: XCTestCase {
    func testKnownMessages() {
        XCTAssertEqual(DDC.write(DDC.brightness, 50), [0x84, 0x03, 0x10, 0x00, 0x32, 0x9A])
        XCTAssertEqual(DDC.read(DDC.brightness), [0x82, 0x01, 0x10, 0xFD])
    }
    func testAnswer() {
        var a: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x32]
        a.append(a.reduce(0x50, ^))
        XCTAssertEqual(DDC.parse(a, for: 0x10)?.value, 50)
        XCTAssertEqual(DDC.parse(a, for: 0x10)?.maximum, 100)
        XCTAssertNil(DDC.parse(a, for: 0x12), "answer to something else")
        a[9] = 0x33
        XCTAssertNil(DDC.parse(a, for: 0x10), "damaged")
        XCTAssertNil(DDC.parse([], for: 0x10))
        XCTAssertNil(DDC.parse([UInt8](repeating: 0, count: 11), for: 0x10))
    }
}
