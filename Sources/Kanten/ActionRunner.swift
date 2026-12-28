import AppKit
import KantenCore

/// Runs what is assigned to a corner. Returns what the overlay should say.
struct ActionRunner {
    let media: Media
    let volume: AudioLevel
    let microphone: AudioLevel
    let cleaning: CleaningMode

    func run(_ action: Action) -> (symbol: String, text: String)? {
        switch action {
        case .nothing: return nil
        case .playPause: return send(.playPause, "playpause", action.name)
        case .nextTrack: return send(.nextTrack, "forward.end", action.name)
        case .previousTrack: return send(.previousTrack, "backward.end", action.name)
        case .mute:
            guard let muted = volume.toggleMute() else { return failure(tr("This audio device cannot be muted", "Dieses Tongerät hat keinen Stummschalter")) }
            return muted ? ("speaker.slash", tr("Sound off", "Ton aus")) : ("speaker.wave.2", tr("Sound on", "Ton an"))
        case .muteMicrophone:
            guard let muted = microphone.toggleMute() else { return failure(microphone.hint) }
            return muted ? ("mic.slash", tr("Microphone off", "Mikrofon aus")) : ("mic", tr("Microphone on", "Mikrofon an"))
        case .nextOutput:
            guard let new = AudioOutput.next() else { return failure(tr("No other audio output connected", "Kein anderer Tonausgang verbunden")) }
            return ("hifispeaker", new.name)
        case .lock: return SystemActions.lock() ? nil : failure(SystemActions.lockHint)
        case .displayOff: return SystemActions.turnDisplayOff() ? nil : failure(tr("The display could not be turned off", "Display lässt sich nicht ausschalten"))
        case .clean:
            cleaning.start()
            return nil
        case .windowLeft, .windowRight, .windowFull: return SystemActions.moveWindow(action, name: action.name)
        case .missionControl: return open("/System/Applications/Mission Control.app")
        case .screenshot: return open("/System/Applications/Utilities/Screenshot.app")
        case .app(let path): return open(path)
        case .shortcut(let name):
            return SystemActions.runShortcut(name) ? ("bolt", name) : failure(tr("The shortcut could not be started", "Kurzbefehl ließ sich nicht starten"))
        }
    }
    private func failure(_ text: String) -> (String, String) { ("exclamationmark.circle", text) }
    private func send(_ command: MediaCommand, _ symbol: String, _ text: String) -> (String, String) {
        media.send(command) ? (symbol, text) : failure(media.arrowKeyHint)
    }
    private func open(_ path: String) -> (String, String)? {
        guard FileManager.default.fileExists(atPath: path) else { return failure(tr("App not found", "Programm nicht gefunden")) }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init())
        return nil
    }
}

extension Action {
    var name: String {
        switch self {
        case .nothing: return tr("Nothing", "Nichts")
        case .playPause: return tr("Play / Pause", "Pause / Weiter")
        case .nextTrack: return tr("Next track", "Nächster Titel")
        case .previousTrack: return tr("Previous track", "Voriger Titel")
        case .mute: return tr("Mute sound", "Ton aus / an")
        case .muteMicrophone: return tr("Mute microphone", "Mikrofon aus / an")
        case .nextOutput: return tr("Next audio output", "Tonausgang wechseln")
        case .lock: return tr("Lock Mac", "Mac sperren")
        case .displayOff: return tr("Turn display off", "Display ausschalten")
        case .clean: return tr("Clean trackpad", "Trackpad putzen")
        case .windowLeft: return tr("Window left half", "Fenster links")
        case .windowRight: return tr("Window right half", "Fenster rechts")
        case .windowFull: return tr("Window full size", "Fenster ganz groß")
        case .missionControl: return "Mission Control"
        case .screenshot: return tr("Screenshot", "Bildschirmfoto")
        case .shortcut(let name): return name
        case .app(let path): return URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        }
    }
}

extension Control {
    var name: String {
        switch self {
        case .off: return tr("Off", "Aus")
        case .scrub: return tr("Scrub", "Spulen")
        case .changeTrack: return tr("Change track", "Titel wechseln")
        case .volume: return tr("Volume", "Lautstärke")
        case .microphone: return tr("Microphone", "Mikrofon")
        case .tabs: return tr("Switch tabs", "Tab wechseln")
        case .zoom: return "Zoom"
        case .appVolume: return tr("App volume", "Lautstärke je Programm")
        case .warmth: return tr("Display warmth", "Warmes Licht")
        case .scroll: return tr("Scroll", "Scrollen")
        case .undo: return tr("Undo / redo", "Rückgängig")
        case .clipboard: return tr("Clipboard", "Zwischenablage")
        case .switchApps: return tr("Switch apps", "Programm wechseln")
        case .alertVolume: return tr("Alert volume", "Warntöne")
        case .display: return "Display"
        case .keyboardLight: return tr("Keyboard light", "Tastaturlicht")
        case .arrowKeys: return tr("Scrub with ← →", "Spulen mit ← →")
        }
    }
}

extension Edge {
    var name: String { [.top: tr("top", "oben"), .bottom: tr("bottom", "unten"), .left: tr("left", "links"), .right: tr("right", "rechts")][self]! }
}
extension Corner {
    var name: String {
        [.topLeft: tr("top left", "oben links"), .topRight: tr("top right", "oben rechts"),
         .bottomLeft: tr("bottom left", "unten links"), .bottomRight: tr("bottom right", "unten rechts")][self]!
    }
}
