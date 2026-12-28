import Foundation

/// Kanten 1.0.0 saved its settings with German names. This turns them into today's names, so nobody loses their setup.
public enum LegacySettings {
    private static let edges = ["unten": "bottom", "links": "left", "rechts": "right", "oben": "top"]
    private static let corners = ["obenLinks": "topLeft", "obenRechts": "topRight", "untenLinks": "bottomLeft", "untenRechts": "bottomRight"]
    private static let controls = [
        "spulen": "scrub", "pfeile": "arrowKeys", "titel": "changeTrack", "lautstaerke": "volume",
        "mikrofon": "microphone", "display": "display", "tastaturlicht": "keyboardLight", "aus": "off",
    ]
    private static let actions = [
        "nichts": "nothing", "pause": "playPause", "naechster": "nextTrack", "voriger": "previousTrack", "stumm": "mute",
        "mikrofonStumm": "muteMicrophone", "sperren": "lock", "displayAus": "displayOff", "missionControl": "missionControl", "bildschirmfoto": "screenshot",
    ]
    private static let choices: [String: (name: String, values: [String: String])] = [
        "klicken": ("clickStrength", ["aus": "off", "leicht": "light", "mittel": "medium", "kraeftig": "strong"]),
        "abstand": ("clickSpacing", ["eins": "one", "fuenf": "five", "zehn": "ten"]),
        "rand": ("edgeWidth", ["schmal": "narrow", "normal": "normal", "breit": "wide"]),
        "tempo": ("speed", ["ruhig": "slow", "normal": "normal", "schnell": "fast"]),
        "taste": ("holdKey", ["keine": "none", "fn": "fn", "option": "option"]),
    ]
    private static let switches = ["an": "isOn", "schonGestartet": "launchedBefore"]

    /// Returns only what was really set before. Empty for a fresh installation.
    public static func translate(_ old: [String: Any]) -> [String: Any] {
        var new: [String: Any] = [:]
        for (name, newName) in switches { if let value = old[name] as? Bool { new[newName] = value } }
        for (name, choice) in choices { if let value = (old[name] as? String).flatMap({ choice.values[$0] }) { new[choice.name] = value } }
        if let mappings = old["belegungen"] as? [String: [String: String]] {
            new["mappings"] = mappings.mapValues(translate(mapping:))
        } else if let off = old["aus"] as? [String], !off.isEmpty {
            // Up to 0.3.0 edges could only be switched off.
            var mapping = Mapping.standard
            for name in off { edges[name].flatMap(Edge.init(rawValue:)).map { mapping[$0] = .off } }
            new["mappings"] = ["": mapping.stored]
        }
        return new
    }
    private static func translate(mapping old: [String: String]) -> [String: String] {
        var new = ["on": old["an"] ?? "1"]
        for (name, newName) in edges { new[newName] = old[name].flatMap { controls[$0] } }
        for (name, newName) in corners { new[newName] = old[name].flatMap(translate(action:)) }
        return new
    }
    private static func translate(action old: String) -> String? {
        for (kind, newKind) in [("kurzbefehl:", "shortcut:"), ("programm:", "app:")] where old.hasPrefix(kind) {
            return newKind + old.dropFirst(kind.count)
        }
        return actions[old]
    }
}
