import CoreGraphics
import Foundation
import KantenCore

/// SwiftUI has an `Edge` too. In this app it always means the edge of the trackpad.
typealias Edge = KantenCore.Edge
/// The same with Apple's old Carbon, which knows the keyboard layouts.
typealias Control = KantenCore.Control

enum Language: String, CaseIterable {
    case english = "en", german = "de"
    var name: String { self == .english ? "English" : "Deutsch" }
}
/// The text in the language chosen in the settings. Both sit side by side, so no translation gets forgotten.
func tr(_ english: String, _ german: String) -> String { Preferences.shared.language == .german ? german : english }

enum EdgeWidth: String, CaseIterable {
    case narrow, normal, wide
    var mm: Double { [.narrow: 5, .normal: 7, .wide: 10][self]! }
    var name: String { [.narrow: tr("Narrow", "Schmal"), .normal: "Normal", .wide: tr("Wide", "Breit")][self]! + ", \(Int(mm)) mm" }
}
extension StartZone {
    var name: String {
        [.whole: tr("Anywhere", "Überall"), .middle: tr("Only the middle", "Nur in der Mitte"), .lowerQuarter: tr("Sides: lower quarter", "Seiten: unteres Viertel")][self]!
    }
}
extension PalmGuard {
    var name: String { [.relaxed: tr("Relaxed", "Locker"), .normal: "Normal", .strong: tr("Strict", "Streng")][self]! }
}
/// Where a double tap on an edge jumps to.
enum EdgeTap: String, CaseIterable {
    case off, quarter, half, full
    var value: Double { [.off: 0, .quarter: 0.25, .half: 0.5, .full: 1][self]! }
    var name: String { self == .off ? tr("Nothing", "Nichts") : "\(Int(value * 100))" + tr("% and back", " % und zurück") }
}
enum ClickSpacing: String, CaseIterable {
    case one, five, ten
    var fraction: Double { [.one: 0.01, .five: 0.05, .ten: 0.1][self]! }
    var name: String {
        let percent = Int((fraction * 100).rounded())
        return tr("every \(percent)%", "alle \(percent) %")
    }
}
enum Speed: String, CaseIterable {
    case slow, normal, fast
    var factor: Double { [.slow: 0.6, .normal: 1, .fast: 1.6][self]! }
    var name: String { [.slow: tr("Slow", "Ruhig"), .normal: "Normal", .fast: tr("Fast", "Schnell")][self]! }
}
enum HoldKey: String, CaseIterable {
    case none, fn, option
    var name: String { [.none: tr("Always", "Immer"), .fn: tr("Only with fn", "Nur mit fn"), .option: tr("Only with ⌥", "Nur mit ⌥")][self]! }
    var isSatisfied: Bool {
        let keys = CGEventSource.flagsState(.combinedSessionState)
        switch self {
        case .none: return true
        case .fn: return keys.contains(.maskSecondaryFn)
        case .option: return keys.contains(.maskAlternate)
        }
    }
}

/// Everything that can be set. Survives quitting.
final class Preferences {
    static let shared = Preferences()
    /// Called after every change.
    var changed: () -> Void = {}
    private let d = UserDefaults.standard

    private init() {
        d.register(defaults: ["isOn": true])
        if d.integer(forKey: "settingsVersion") < 2 {
            for (name, value) in LegacySettings.translate(d.dictionaryRepresentation()) { d.set(value, forKey: name) }
            d.set(2, forKey: "settingsVersion")
        }
    }
    private func read<T: RawRepresentable>(_ name: String, _ fallback: T) -> T where T.RawValue == String {
        d.string(forKey: name).flatMap(T.init(rawValue:)) ?? fallback
    }
    private func write(_ value: Any?, _ name: String) { d.set(value, forKey: name); changed() }

    var isOn: Bool { get { d.bool(forKey: "isOn") } set { write(newValue, "isOn") } }
    var language: Language { get { read("language", .english) } set { write(newValue.rawValue, "language") } }
    var clickStrength: Clicker.Strength { get { read("clickStrength", .strong) } set { write(newValue.rawValue, "clickStrength") } }
    var clickSpacing: ClickSpacing { get { read("clickSpacing", .five) } set { write(newValue.rawValue, "clickSpacing") } }
    var edgeWidth: EdgeWidth { get { read("edgeWidth", .normal) } set { write(newValue.rawValue, "edgeWidth") } }
    var startZone: StartZone { get { read("startZone", .whole) } set { write(newValue.rawValue, "startZone") } }
    var palmGuard: PalmGuard { get { read("palmGuard", .normal) } set { write(newValue.rawValue, "palmGuard") } }
    var edgeTap: EdgeTap { get { read("edgeTap", .off) } set { write(newValue.rawValue, "edgeTap") } }
    /// In a call corners need fn, so nobody locks the Mac by accident.
    var guardInCalls: Bool { get { d.bool(forKey: "guardInCalls") } set { write(newValue, "guardInCalls") } }
    /// What the dial moves after a diagonal swipe out of a corner.
    var dial: Control { get { read("dial", .off) } set { write(newValue.rawValue, "dial") } }
    var speed: Speed { get { read("speed", .normal) } set { write(newValue.rawValue, "speed") } }
    var holdKey: HoldKey { get { read("holdKey", .none) } set { write(newValue.rawValue, "holdKey") } }
    /// Copy of the app that people want to keep outside of Applications, so Kanten asks only once.
    var keptOutside: String? { get { d.string(forKey: "keptOutside") } set { d.set(newValue, forKey: "keptOutside") } }
    var launchedBefore: Bool { get { d.bool(forKey: "launchedBefore") } set { d.set(newValue, forKey: "launchedBefore") } }

    private static let resettable = ["clickStrength", "clickSound", "clickSpacing", "edgeWidth", "startZone", "palmGuard", "edgeTap", "guardInCalls", "dial", "speed", "holdKey", "mappings"]
    /// Everything as on the first day, except for the language. Returns what was set before.
    func reset() -> [String: Any] {
        let before = d.dictionaryRepresentation().filter { Self.resettable.contains($0.key) }
        Self.resettable.forEach(d.removeObject)
        changed()
        return before
    }
    func restore(_ before: [String: Any]) {
        Self.resettable.forEach { d.set(before[$0], forKey: $0) }
        changed()
    }

    /// The key is the bundle identifier of an app, "" applies everywhere.
    var mappings: [String: Mapping] {
        get {
            var all = (d.dictionary(forKey: "mappings") as? [String: [String: String]] ?? [:]).mapValues(Mapping.init(stored:))
            if all[""] == nil { all[""] = .standard }
            return all
        }
        set { write(newValue.mapValues(\.stored), "mappings") }
    }
    func mapping(for app: String?) -> Mapping {
        let all = mappings
        return app.flatMap { all[$0] } ?? all[""]!
    }
}
