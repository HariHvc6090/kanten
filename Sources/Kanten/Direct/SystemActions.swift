import Foundation
import KantenCore

/// What the corners trigger on the Mac itself.
enum SystemActions {
    static let controls = Control.allCases.filter { $0 != .arrowKeys }
    static let dials = Control.dials.filter(controls.contains)
    static let actions = Action.simple
    static var lockHint: String { tr("This Mac cannot be locked from here", "Sperren geht auf diesem Mac nicht") }

    static func lock() -> Bool {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_NOW), let f = dlsym(lib, "SACLockScreenImmediate") else { return false }
        _ = unsafeBitCast(f, to: (@convention(c) () -> Int32).self)()
        return true
    }
    private static let tiler = WindowTiler()
    static func moveWindow(_ action: Action, name: String) -> (symbol: String, text: String)? {
        guard Permissions.keys else { return ("exclamationmark.circle", Permissions.keysMissing) }
        let place: WindowTiler.Place = action == .windowLeft ? .left : action == .windowRight ? .right : .full
        switch tiler.put(place) {
        case .done: return (action == .windowLeft ? "rectangle.lefthalf.filled" : action == .windowRight ? "rectangle.righthalf.filled" : "rectangle.fill", name)
        case .back: return ("arrow.uturn.backward", tr("Window back", "Fenster zurück"))
        case .noWindow: return ("exclamationmark.circle", tr("No window found", "Kein Fenster gefunden"))
        case .refused: return ("exclamationmark.circle", tr("This window cannot be moved", "Dieses Fenster lässt sich nicht verschieben"))
        }
    }
    static func turnDisplayOff() -> Bool { start("/usr/bin/pmset", ["displaysleepnow"]) }
    static func runShortcut(_ name: String) -> Bool { start("/usr/bin/shortcuts", ["run", name]) }

    private static func start(_ path: String, _ arguments: [String]) -> Bool {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = arguments
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        return (try? p.run()) != nil
    }

    /// All shortcuts from the Shortcuts app.
    static func shortcuts() async -> [String] {
        await Task.detached {
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["list"]
            p.standardOutput = out
            p.standardError = FileHandle.nullDevice
            guard (try? p.run()) != nil else { return [] }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        }.value
    }
}
