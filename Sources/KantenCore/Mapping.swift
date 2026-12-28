import Foundation

/// What an edge controls.
public enum Control: String, CaseIterable, Sendable {
    case scrub, arrowKeys, changeTrack, volume, microphone, display, keyboardLight, off
    case alertVolume, switchApps
}

/// The four corners of the trackpad.
public enum Corner: String, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight
    public var isTop: Bool { self == .topLeft || self == .topRight }
    public var isLeft: Bool { self == .topLeft || self == .bottomLeft }
}

/// What a double tap in a corner triggers.
public enum Action: Hashable, Sendable {
    case nothing, playPause, nextTrack, previousTrack, mute, muteMicrophone, lock, displayOff, missionControl, screenshot, nextOutput
    case shortcut(String)
    case app(String)

    public static let simple: [Action] = [.nothing, .playPause, .nextTrack, .previousTrack, .mute, .muteMicrophone, .lock, .nextOutput, .displayOff, .missionControl, .screenshot]

    /// For saving.
    public var stored: String {
        switch self {
        case .shortcut(let name): return "shortcut:" + name
        case .app(let path): return "app:" + path
        default: return "\(self)"
        }
    }
    public init?(stored: String) {
        for (kind, make) in [("shortcut:", Action.shortcut), ("app:", Action.app)] where stored.hasPrefix(kind) {
            let rest = String(stored.dropFirst(kind.count))
            guard !rest.isEmpty else { return nil }
            self = make(rest)
            return
        }
        guard let action = Action.simple.first(where: { $0.stored == stored }) else { return nil }
        self = action
    }
}

/// What all edges and corners do, either everywhere or in one app.
public struct Mapping: Equatable, Sendable {
    public var isOn = true
    private var edges: [Edge: Control]
    private var corners: [Corner: Action]

    public static let standard = Mapping(
        edges: [.bottom: .scrub, .left: .keyboardLight, .right: .display, .top: .volume],
        corners: [.topLeft: .playPause, .topRight: .mute])

    public init(edges: [Edge: Control] = [:], corners: [Corner: Action] = [:]) {
        self.edges = edges; self.corners = corners
    }
    public subscript(edge: Edge) -> Control {
        get { edges[edge] ?? .off }
        set { edges[edge] = newValue }
    }
    public subscript(corner: Corner) -> Action {
        get { corners[corner] ?? .nothing }
        set { corners[corner] = newValue }
    }
    public var activeEdges: Set<Edge> { isOn ? Set(Edge.allCases.filter { self[$0] != .off }) : [] }
    public var activeCorners: Set<Corner> { isOn ? Set(Corner.allCases.filter { self[$0] != .nothing }) : [] }

    /// Unassigned and explicitly “off” are the same thing.
    public static func == (a: Mapping, b: Mapping) -> Bool { a.stored == b.stored }

    /// For saving. Unknown values from a newer version read as “off” or “nothing”.
    public var stored: [String: String] {
        var d = ["on": isOn ? "1" : "0"]
        for e in Edge.allCases { d[e.rawValue] = self[e].rawValue }
        for c in Corner.allCases { d[c.rawValue] = self[c].stored }
        return d
    }
    public init(stored d: [String: String]) {
        self.init()
        isOn = d["on"] != "0"
        for e in Edge.allCases { self[e] = d[e.rawValue].flatMap(Control.init) ?? .off }
        for c in Corner.allCases { self[c] = d[c.rawValue].flatMap(Action.init(stored:)) ?? .nothing }
    }
}
