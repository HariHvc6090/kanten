import Foundation

/// What an edge controls.
public enum Control: String, CaseIterable, Sendable {
    case scrub, arrowKeys, changeTrack, volume, microphone, display, keyboardLight, off
    case alertVolume, switchApps, tabs, zoom, undo, scroll, warmth, appVolume, clipboard

    /// What belongs together in a menu.
    public static let groups: [[Control]] = [
        [.volume, .appVolume, .alertVolume, .microphone], [.display, .keyboardLight, .warmth], [.scrub, .arrowKeys, .changeTrack],
        [.tabs, .zoom, .undo, .scroll], [.switchApps, .clipboard], [.off],
    ]
    /// What makes sense on a dial.
    public static let dials: [Control] = [.off, .volume, .display, .scrub, .arrowKeys, .zoom, .undo, .tabs, .scroll]
    /// Works with shortcuts of the app in front, step by step.
    public var stepsPerSwipe: Double? { [.tabs: 10, .zoom: 10, .undo: 16][self] }
    /// macOS only lets this through with the permission "Accessibility".
    public var pressesKeys: Bool { stepsPerSwipe != nil || self == .scroll }
}

/// The four corners of the trackpad.
public enum Corner: String, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight
    public var isTop: Bool { self == .topLeft || self == .topRight }
    public var isLeft: Bool { self == .topLeft || self == .bottomLeft }
}

/// What a double tap in a corner triggers.
public enum Action: Hashable, Sendable {
    case nothing, playPause, nextTrack, previousTrack, mute, muteMicrophone, lock, displayOff, missionControl, screenshot, nextOutput, windowLeft, windowRight, windowFull, clean
    case shortcut(String)
    case app(String)

    public static let simple: [Action] = [.nothing, .playPause, .nextTrack, .previousTrack, .mute, .muteMicrophone, .lock, .nextOutput, .displayOff, .missionControl, .screenshot, .clean, .windowLeft, .windowRight, .windowFull]

    public static let groups: [[Action]] = [
        [.playPause, .nextTrack, .previousTrack], [.mute, .muteMicrophone, .nextOutput], [.lock, .displayOff, .missionControl, .screenshot, .clean],
        [.windowLeft, .windowRight, .windowFull], [.nothing],
    ]
    public static let windows: [Action] = [.windowLeft, .windowRight, .windowFull]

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
    /// A setup that suits an app, based on the one people use everywhere. `nil` if there is nothing special about the app.
    public static func suggestion(for app: String, basedOn base: Mapping) -> Mapping? {
        var m = base
        m.isOn = true
        if browsers.contains(app) || app == "com.apple.finder" { m[.left] = .zoom; m[.bottom] = .tabs }
        else if documents.contains(where: app.hasPrefix) { m[.left] = .zoom; m[.bottom] = .undo }
        else { return nil }
        return m
    }
    public static let browsers: Set<String> = [
        "com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.google.Chrome", "org.mozilla.firefox", "com.microsoft.edgemac",
        "company.thebrowser.Browser", "company.thebrowser.dia", "com.brave.Browser", "com.operasoftware.Opera", "com.vivaldi.Vivaldi",
        "com.duckduckgo.macos.browser", "com.kagi.kagimacOS", "app.zen-browser.zen",
    ]
    private static let documents = [
        "com.apple.Preview", "com.apple.TextEdit", "com.apple.iWork.", "com.apple.Pages", "com.apple.Numbers", "com.apple.Keynote", "com.apple.freeform",
        "com.microsoft.Word", "com.microsoft.Excel", "com.microsoft.Powerpoint", "com.adobe.", "com.figma.", "com.bohemiancoding.sketch", "com.pixelmatorteam.",
    ]

    public subscript(edge: Edge) -> Control {
        get { edges[edge] ?? .off }
        set { edges[edge] = newValue }
    }
    public subscript(corner: Corner) -> Action {
        get { corners[corner] ?? .nothing }
        set { corners[corner] = newValue }
    }
    public var activeEdges: Set<Edge> { isOn ? Set(Edge.allCases.filter { self[$0] != .off }) : [] }
    public func uses(_ control: Control) -> Bool { activeEdges.contains { self[$0] == control } }
    public var pressesKeys: Bool { activeEdges.contains { self[$0].pressesKeys } || activeCorners.contains { Action.windows.contains(self[$0]) } }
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
