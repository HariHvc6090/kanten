import XCTest
@testable import KantenCore

final class LegacySettingsTests: XCTestCase {
    func testSettingsFrom100Survive() {
        let old: [String: Any] = [
            "an": false, "klicken": "kraeftig", "abstand": "zehn", "rand": "breit", "tempo": "ruhig", "taste": "option", "schonGestartet": true,
            "belegungen": [
                "": ["an": "1", "unten": "spulen", "links": "tastaturlicht", "rechts": "display", "oben": "lautstaerke",
                     "obenLinks": "pause", "obenRechts": "stumm", "untenLinks": "voriger", "untenRechts": "naechster"],
                "com.example.app": ["an": "0", "unten": "titel", "links": "mikrofon", "rechts": "aus", "oben": "pfeile",
                                    "obenLinks": "kurzbefehl:Licht: an", "obenRechts": "programm:/Applications/Safari.app", "untenLinks": "nichts", "untenRechts": "displayAus"],
            ],
        ]
        let new = LegacySettings.translate(old)
        XCTAssertEqual(new["isOn"] as? Bool, false); XCTAssertEqual(new["launchedBefore"] as? Bool, true)
        XCTAssertEqual(new["clickStrength"] as? String, "strong"); XCTAssertEqual(new["clickSpacing"] as? String, "ten")
        XCTAssertEqual(new["edgeWidth"] as? String, "wide"); XCTAssertEqual(new["speed"] as? String, "slow"); XCTAssertEqual(new["holdKey"] as? String, "option")

        let mappings = (new["mappings"] as! [String: [String: String]]).mapValues(Mapping.init(stored:))
        var everywhere = Mapping.standard
        everywhere[.bottomLeft] = .previousTrack; everywhere[.bottomRight] = .nextTrack
        XCTAssertEqual(mappings[""], everywhere)
        var one = Mapping(edges: [.bottom: .changeTrack, .left: .microphone, .top: .arrowKeys],
                          corners: [.topLeft: .shortcut("Licht: an"), .topRight: .app("/Applications/Safari.app"), .bottomRight: .displayOff])
        one.isOn = false
        XCTAssertEqual(mappings["com.example.app"], one)
    }
    func testDisabledEdgesFrom030() {
        let new = LegacySettings.translate(["aus": ["links"]])
        let m = Mapping(stored: (new["mappings"] as! [String: [String: String]])[""]!)
        XCTAssertEqual(m[.left], .off); XCTAssertEqual(m[.top], .volume)
    }
    func testFreshInstallationStaysEmpty() {
        XCTAssertTrue(LegacySettings.translate([:]).isEmpty)
        XCTAssertTrue(LegacySettings.translate(["aus": [String](), "klicken": "unknown"]).isEmpty)
    }
}
