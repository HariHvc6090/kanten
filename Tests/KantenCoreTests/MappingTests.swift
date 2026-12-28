import XCTest
@testable import KantenCore

final class TapRecognizerTests: XCTestCase {
    let geometry = SwipeRecognizer.Geometry(width: 125, height: 77)

    /// One tap at (x, y) in mm: touch, maybe slip, lift.
    func tap(_ t: inout TapRecognizer, _ x: Double, _ y: Double, at start: Double, duration: Double = 0.1, slips: Double = 0) -> [TapRecognizer.Message] {
        var m: [TapRecognizer.Message] = []
        for (i, z) in [0, 0.5, 1].enumerated() {
            let f = Finger(id: 1, x: (x + slips * Double(i) / 2) / 125, y: y / 77)
            if let e = t.process([f], time: start + duration * z * 0.99) { m.append(e) }
        }
        if let e = t.process([], time: start + duration) { m.append(e) }
        return m
    }
    func testDoubleTapInEveryCorner() {
        for (corner, x, y) in [(Corner.topLeft, 4.0, 73.0), (.topRight, 121, 73), (.bottomLeft, 4, 4), (.bottomRight, 121, 4)] {
            var t = TapRecognizer(geometry: geometry)
            XCTAssertEqual(tap(&t, x, y, at: 0), [.touched(.corner(corner))])
            XCTAssertEqual(tap(&t, x, y, at: 0.25), [.touched(.corner(corner)), .doubleTapped(.corner(corner))])
            XCTAssertEqual(tap(&t, x, y, at: 0.5), [.touched(.corner(corner))], "a third tap starts over")
        }
    }
    func testTooSlow() {
        var t = TapRecognizer(geometry: geometry)
        _ = tap(&t, 4, 73, at: 0)
        XCTAssertEqual(tap(&t, 4, 73, at: 0.6), [.touched(.corner(.topLeft))])
    }
    func testHoldingAndSwipingAreNotTaps() {
        var t = TapRecognizer(geometry: geometry)
        XCTAssertEqual(tap(&t, 4, 73, at: 0, duration: 0.6), [.touched(.corner(.topLeft)), .released])
        XCTAssertEqual(tap(&t, 4, 73, at: 1, slips: 8), [.touched(.corner(.topLeft)), .released])
    }
    func testTwoDifferentCorners() {
        var t = TapRecognizer(geometry: geometry)
        _ = tap(&t, 4, 73, at: 0)
        XCTAssertEqual(tap(&t, 121, 73, at: 0.2), [.touched(.corner(.topRight))])
    }
    func testMiddleEdgeAndDisabled() {
        var t = TapRecognizer(geometry: geometry, active: [.corner(.topLeft)])
        XCTAssertEqual(tap(&t, 60, 40, at: 0), [])
        XCTAssertEqual(tap(&t, 60, 73, at: 1), [])
        XCTAssertEqual(tap(&t, 121, 73, at: 2), [])
    }
    func testSecondFinger() {
        var t = TapRecognizer(geometry: geometry)
        _ = t.process([Finger(id: 1, x: 0.02, y: 0.97)], time: 0)
        XCTAssertEqual(t.process([Finger(id: 1, x: 0.02, y: 0.97), Finger(id: 2, x: 0.5, y: 0.5)], time: 0.05), .released)
        XCTAssertNil(t.process([], time: 0.1))
    }
}

final class MappingTests: XCTestCase {
    func testSaveAndLoad() {
        var m = Mapping.standard
        m[.left] = .microphone; m[.bottomRight] = .shortcut("Light: on"); m[.bottomLeft] = .app("/Applications/Safari.app"); m.isOn = false
        XCTAssertEqual(Mapping(stored: m.stored), m)
    }
    func testStandardIsEqualAfterSaving() {
        XCTAssertEqual(Mapping(stored: Mapping.standard.stored), .standard)
        var m = Mapping(); m[.left] = .off; m[.topLeft] = .nothing
        XCTAssertEqual(m, Mapping())
    }
    func testEveryControlAndActionCanBeSaved() {
        for a in Action.simple { XCTAssertEqual(Action(stored: a.stored), a) }
        XCTAssertEqual(Set(Action.simple.map(\.stored)).count, Action.simple.count)
        for c in Control.allCases {
            var m = Mapping(); m[.top] = c
            XCTAssertEqual(Mapping(stored: m.stored)[.top], c)
        }
    }
    func testUnknownValuesTurnOff() {
        let m = Mapping(stored: ["bottom": "doesnotexist", "topLeft": "app:", "top": "display"])
        XCTAssertEqual(m[.bottom], .off); XCTAssertEqual(m[.topLeft], .nothing); XCTAssertEqual(m[.top], .display)
        XCTAssertTrue(m.isOn)
    }
    func testNothingIsActiveWhenOff() {
        var m = Mapping.standard
        XCTAssertEqual(m.activeEdges.count, 4); XCTAssertEqual(m.activeCorners, [.topLeft, .topRight])
        m[.left] = .off; XCTAssertFalse(m.activeEdges.contains(.left))
        m.isOn = false; XCTAssertTrue(m.activeEdges.isEmpty && m.activeCorners.isEmpty)
    }
}

final class SuggestionTests: XCTestCase {
    func testSuitsTheApp() {
        var base = Mapping.standard
        base[.top] = .microphone; base.isOn = false
        let safari = Mapping.suggestion(for: "com.apple.Safari", basedOn: base)
        XCTAssertEqual(safari?[.bottom], .tabs); XCTAssertEqual(safari?[.left], .zoom)
        XCTAssertEqual(safari?[.top], .microphone, "the rest stays")
        XCTAssertEqual(safari?.isOn, true)
        XCTAssertEqual(Mapping.suggestion(for: "com.apple.iWork.Pages", basedOn: base)?[.bottom], .undo)
        XCTAssertNil(Mapping.suggestion(for: "com.spotify.client", basedOn: base))
    }
}

final class GroupTests: XCTestCase {
    /// Otherwise something new would be missing from the menus.
    func testNothingIsMissingFromTheMenus() {
        XCTAssertEqual(Set(Control.groups.joined()), Set(Control.allCases))
        XCTAssertEqual(Control.groups.joined().count, Control.allCases.count)
        XCTAssertEqual(Set(Action.groups.joined()), Set(Action.simple))
        for a in Action.simple { XCTAssertEqual(Action(stored: a.stored), a) }
        for c in Control.allCases { XCTAssertEqual(Mapping(stored: Mapping(edges: [.top: c]).stored)[.top], c) }
    }
}
