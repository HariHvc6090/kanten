import AppKit
import KantenCore
import SwiftUI

/// Leads through the first minutes with Kanten.
final class IntroductionModel: ObservableObject {
    enum Page {
        case welcome, tryOut, login, done
        case install
    }

    let pages: [Page]
    @Published private(set) var page: Page
    @Published private(set) var tour: Tour
    /// What was just tried successfully. Stays visible for a moment before the next step comes.
    @Published private(set) var justDone: Tour.Step?
    @Published private(set) var installFailed = false
    @Published var hasTrackpad = true
    let settings: SettingsModel
    private(set) var hasAnsweredLogin = false

    var close: () -> Void = {}
    var openSettings: () -> Void = {}

    /// `onlyInstall`: people know the app already, but opened it from the wrong place, e.g. an update from its download.
    init(settings: SettingsModel, isInstalled: Bool = AppDelegate.isInApplications, onlyInstall: Bool = false) {
        self.settings = settings
        tour = Tour(mapping: settings.prefs.mapping(for: nil))
        // Without a fixed place there is nothing that could start by itself.
        pages = isInstalled ? [.welcome, .tryOut, .login, .done] : onlyInstall ? [.install] : [.install, .welcome, .tryOut, .done]
        page = pages[0]
    }
    private var index: Int { pages.firstIndex(of: page)! }
    /// Finding a fixed place comes before the introduction and does not count.
    var number: String? {
        let counted = pages.filter { $0 != before }
        return counted.firstIndex(of: page).map { "\($0 + 1) / \(counted.count)" }
    }
    private let before: Page? = .install
    var canGoBack: Bool { index > 0 && page != .done }
    func next() { if index + 1 < pages.count { page = pages[index + 1] } else { close() } }
    func back() { if index > 0 { page = pages[index - 1] } }

    /// The step to show on the page for trying out.
    var step: Tour.Step? { justDone ?? tour.current }
    func didUse(_ step: Tour.Step) {
        guard page == .tryOut, tour.didUse(step) else { return }
        justDone = step
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
            if self?.justDone == step { self?.justDone = nil }
        }
    }
    func answerLogin(_ yes: Bool) {
        hasAnsweredLogin = true
        settings.setLaunchesAtLogin(yes)
        next()
    }

    /// Copies the app to Applications and goes on from there.
    func install() {
        do {
            let place = try Installer.install(Bundle.main.bundleURL, into: Installer.folder)
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            NSWorkspace.shared.openApplication(at: place, configuration: configuration) { [weak self] app, _ in
                DispatchQueue.main.async { if app == nil { self?.installFailed = true } else { NSApp.terminate(nil) } }
            }
        } catch { installFailed = true }
    }
}

private func type(_ size: CGFloat) -> Font { .system(size: size, weight: .light, design: .monospaced) }

struct IntroductionView: View {
    @ObservedObject var model: IntroductionModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var mapping: Mapping { model.settings.prefs.mapping(for: nil) }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text(title).font(type(22))
                Spacer()
                if model.page == model.pages.first {
                    Picker("", selection: model.settings.binding(\.language)) { ForEach(Language.allCases, id: \.self) { Text($0.name).tag($0) } }
                        .labelsHidden().fixedSize().accessibilityLabel(tr("Language", "Sprache"))
                        .onChange(of: model.settings.prefs.language) { _, _ in model.objectWillChange.send() }
                }
            }
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            footer
        }
        .padding(24)
        .frame(width: 560, height: 540)
        .font(type(13))
        .background(scheme == .dark ? Color(white: 0.09) : .white)
        .animation(reduceMotion ? nil : .timingCurve(0, 0, 0.5, 1, duration: 0.25), value: model.page)
        .animation(reduceMotion ? nil : .timingCurve(0, 0, 0.5, 1, duration: 0.25), value: model.step)
    }

    private var title: String {
        switch model.page {
        case .install: return tr("A fixed place for Kanten", "Ein fester Platz für Kanten")
        case .welcome: return tr("Welcome to Kanten", "Willkommen bei Kanten")
        case .tryOut: return tr("Try it out", "Probier es aus")
        case .login: return tr("Always there?", "Immer da?")
        case .done: return tr("All set", "Fertig eingerichtet")
        }
    }

    @ViewBuilder private var content: some View {
        switch model.page {
        case .install: install
        case .welcome: welcome
        case .tryOut: tryOut
        case .login: login
        case .done: done
        }
    }
    private func text(_ text: String) -> some View {
        Text(text).lineSpacing(6).fixedSize(horizontal: false, vertical: true)
    }
    private func picture(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 64, weight: .ultraLight)).frame(maxWidth: .infinity).frame(height: 180).accessibilityHidden(true)
    }

    // MARK: Pages

    private var install: some View {
        VStack(alignment: .leading, spacing: 16) {
            picture("folder")
            text(tr("Kanten is still running from the download. In the Applications folder your Mac always finds it again, and it can start by itself.",
                    "Kanten läuft gerade noch aus dem Download. Im Ordner „Programme“ findet dein Mac es immer wieder, und es kann von selbst starten."))
            if model.installFailed {
                Label(tr("That did not work. Please drag Kanten to the Applications folder yourself and open it there.",
                         "Das hat nicht geklappt. Zieh Kanten bitte selbst in den Ordner „Programme“ und öffne es dort."), systemImage: "exclamationmark.circle")
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 24) {
            TrackpadDrawing(mapping: mapping).frame(maxWidth: .infinity)
            text(tr("The four edges of your trackpad are sliders now. Put one finger right on an edge and slide along it. In the middle everything works as before.",
                    "Die vier Ränder deines Trackpads sind jetzt Regler. Leg einen Finger direkt an den Rand und wisch daran entlang. In der Mitte bleibt alles wie gewohnt."))
        }
    }
    private var tryOut: some View {
        VStack(alignment: .leading, spacing: 16) {
            TrackpadDrawing(mapping: mapping, step: model.step, done: model.tour.done, showsFinger: model.justDone == nil).frame(maxWidth: .infinity)
            if model.hasTrackpad {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if model.justDone != nil || model.tour.isFinished { Image(systemName: "checkmark") }
                    text(instruction)
                }
                .frame(minHeight: 64, alignment: .top)
                .id(instruction).transition(.opacity)
            } else { text(noTrackpad).frame(minHeight: 64, alignment: .top) }
            HStack(spacing: 16) {
                ForEach(model.tour.steps, id: \.self) { s in
                    Label(name(s), systemImage: model.tour.done.contains(s) ? "checkmark.circle" : "circle").font(type(11)).lineLimit(1).fixedSize()
                        .opacity(model.tour.done.contains(s) ? 1 : 0.5)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
    private var login: some View {
        VStack(alignment: .leading, spacing: 16) {
            picture("power")
            text(tr("Kanten can start by itself every time you turn on your Mac. Then you never have to open it again.\n\nYou can change this in the settings at any time.",
                    "Kanten kann jedes Mal von selbst starten, wenn du deinen Mac einschaltest. Dann musst du es nie wieder öffnen.\n\nIn den Einstellungen kannst du das jederzeit ändern."))
        }
    }
    private var done: some View {
        VStack(alignment: .leading, spacing: 16) {
            MenuBarDrawing().frame(maxWidth: .infinity).frame(height: 180)
            text(tr("Kanten has no window and no icon in the Dock. You find it at the top of the screen near the clock: the small trackpad. Click it for the settings, to switch the edges off or to quit.\n\nIf you cannot see it, just open Kanten again. Then the settings appear.",
                    "Kanten hat kein Fenster und kein Symbol im Dock. Du findest es ganz oben am Bildschirm in der Nähe der Uhr: das kleine Trackpad. Klick darauf für die Einstellungen, zum Abschalten oder zum Beenden.\n\nSiehst du es nicht, öffne Kanten einfach noch einmal. Dann kommen die Einstellungen."))
        }
    }

    // MARK: Texts for trying out

    private func name(_ step: Tour.Step) -> String {
        switch step {
        case .edge(let e): return mapping[e].name
        case .corner: return tr("Corner", "Ecke")
        }
    }
    private var noTrackpad: String {
        return tr("No built-in trackpad found. Kanten needs a MacBook.", "Kein eingebautes Trackpad gefunden. Kanten braucht ein MacBook.")
    }
    private var instruction: String {
        if model.justDone != nil { return tr("That is how it works.", "Genau so geht es.") }
        switch model.step {
        case nil: return tr("You know everything you need now.", "Du kennst jetzt alles, was du brauchst.")
        case .corner(let c):
            return tr("Now tap twice quickly in the corner at the \(c.name): \(mapping[c].name). Twice again, and it goes back.",
                      "Tipp jetzt zweimal schnell in die Ecke \(c.name): \(mapping[c].name). Noch einmal doppelt, und es ist wieder wie vorher.")
        case .edge(let e):
            let how: String
            switch e {
            case .top: how = tr("Put one finger on the top edge and slide left or right", "Leg einen Finger an den oberen Rand und wisch nach links oder rechts")
            case .bottom: how = tr("Put one finger on the bottom edge and slide left or right", "Leg einen Finger an den unteren Rand und wisch nach links oder rechts")
            case .left: how = tr("Put one finger on the left edge and slide up or down", "Leg einen Finger an den linken Rand und wisch nach oben oder unten")
            case .right: how = tr("Put one finger on the right edge and slide up or down", "Leg einen Finger an den rechten Rand und wisch nach oben oder unten")
            }
            return how + ". " + effect(mapping[e])
        }
    }

    private func effect(_ control: Control) -> String {
        switch control {
        case .off: return ""
        case .volume: return tr("That makes the sound louder or quieter.", "Damit wird der Ton lauter oder leiser.")
        case .display: return tr("That makes the screen brighter or darker.", "Damit wird der Bildschirm heller oder dunkler.")
        case .keyboardLight: return tr("That makes the keys glow brighter or darker.", "Damit leuchten die Tasten heller oder dunkler.")
        case .microphone: return tr("That makes your microphone more or less sensitive.", "Damit wird dein Mikrofon empfindlicher oder leiser.")
        case .tabs: return tr("That goes through the tabs of the app in front.", "Damit gehst du durch die Tabs des vorderen Programms.")
        case .zoom: return tr("That makes what you see bigger or smaller.", "Damit wird der Inhalt größer oder kleiner.")
        case .appVolume: return tr("That makes only the app in front louder or quieter.", "Damit wird nur das vordere Programm lauter oder leiser.")
        case .warmth: return tr("That makes the colors of the screen warmer, all the way down turns it off.", "Damit werden die Farben wärmer, ganz unten ist es aus.")
        case .scroll: return tr("That scrolls the page under the pointer.", "Damit scrollst du die Seite unter dem Mauszeiger.")
        case .undo: return tr("That takes back your last steps, or brings them back.", "Damit nimmst du deine letzten Schritte zurück oder holst sie wieder.")
        case .clipboard: return tr("That goes through the last things you copied. Lift the finger to paste.", "Damit gehst du durch das zuletzt Kopierte. Beim Loslassen wird es eingefügt.")
        case .switchApps: return tr("That goes through your open apps. Lift the finger on the one you want.", "Damit gehst du durch deine offenen Programme. Heb den Finger beim gewünschten.")
        case .alertVolume: return tr("That makes notification sounds louder or quieter.", "Damit werden Warntöne und Hinweise lauter oder leiser.")
        case .changeTrack: return tr("That skips to the next or previous song, if one is playing.", "Damit springst du zum nächsten oder vorigen Lied, wenn gerade eins läuft.")
        case .scrub, .arrowKeys: return tr("That moves you forward or back in a song or video, if one is playing.", "Damit springst du in einem Lied oder Video vor oder zurück, wenn gerade eins läuft.")
        }
    }

    // MARK: Buttons

    private var footer: some View {
        HStack(spacing: 8) {
            if model.canGoBack { Button(tr("Back", "Zurück")) { model.back() } }
            if let number = model.number { Text(number).font(type(11)).opacity(0.6).padding(.leading, model.canGoBack ? 8 : 0) }
            Spacer()
            switch model.page {
            case .install:
                Button(tr("Not now", "Nicht jetzt")) { model.next() }
                primary(tr("Put it there", "Dorthin legen")) { model.install() }
            case .welcome: primary(tr("Continue", "Weiter")) { model.next() }
            case .tryOut:
                if model.tour.isFinished { primary(tr("Continue", "Weiter")) { model.next() } } else { Button(tr("Skip", "Überspringen")) { model.next() } }
            case .login:
                Button(tr("No", "Nein")) { model.answerLogin(false) }
                primary(tr("Yes, start by itself", "Ja, von selbst starten")) { model.answerLogin(true) }
            case .done:
                Button(tr("Open settings", "Einstellungen öffnen")) { model.close(); model.openSettings() }
                primary(tr("Done", "Fertig")) { model.close() }
            }
        }
        .controlSize(.large)
    }
    private func primary(_ title: String, _ work: @escaping () -> Void) -> some View {
        Button(title, action: work).keyboardShortcut(.defaultAction)
    }
}

/// Trackpad from above. Shows what is where, or a finger that demonstrates the next step.
struct TrackpadDrawing: View {
    var mapping: Mapping
    var step: Tour.Step?
    var done: Set<Tour.Step> = []
    var showsFinger = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let size = CGSize(width: 400, height: 246)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.primary.opacity(0.3), lineWidth: 0.5)
            ForEach(Edge.allCases.filter { mapping[$0] != .off }, id: \.self) { e in
                let place: Alignment = [.top: .top, .bottom: .bottom, .left: .leading, .right: .trailing][e]!
                let isBold = step == nil || step == .edge(e)
                Capsule().fill(.primary.opacity(isBold ? 0.9 : 0.15))
                    .frame(width: e.isHorizontal ? 220 : 4, height: e.isHorizontal ? 4 : 130)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place).padding(6)
                Text(mapping[e].name).font(type(12)).opacity(isBold ? 1 : 0.35)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place).padding(24)
            }
            if case .corner(let c) = step {
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.9), lineWidth: 1.5).frame(width: 44, height: 44)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: Alignment(horizontal: c.isLeft ? .leading : .trailing, vertical: c.isTop ? .top : .bottom)).padding(6)
            }
            if let step, showsFinger {
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { context in
                    finger(step, at: reduceMotion ? 0.6 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4))
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Edge.allCases.filter { mapping[$0] != .off }.map { "\($0.name): \(mapping[$0].name)" }.joined(separator: ", "))
    }
    /// `t` runs from 0 to 2.4 seconds. On an edge the finger slides there and back, in a corner it taps twice.
    private func finger(_ step: Tour.Step, at t: Double) -> some View {
        let along = 0.5 - 0.3 * cos(2 * .pi * t / 2.4)
        var place = CGPoint.zero, isDown = true
        switch step {
        case .edge(.top): place = CGPoint(x: along * size.width, y: 10)
        case .edge(.bottom): place = CGPoint(x: along * size.width, y: size.height - 10)
        case .edge(.left): place = CGPoint(x: 10, y: (1 - along) * size.height)
        case .edge(.right): place = CGPoint(x: size.width - 10, y: (1 - along) * size.height)
        case .corner(let c):
            place = CGPoint(x: c.isLeft ? 28 : size.width - 28, y: c.isTop ? 28 : size.height - 28)
            isDown = (0.5..<0.7).contains(t) || (0.9..<1.1).contains(t)
        }
        return Circle().fill(.primary.opacity(isDown ? 0.2 : 0.05)).overlay(Circle().strokeBorder(.primary.opacity(isDown ? 0.6 : 0.25), lineWidth: 1))
            .frame(width: 28, height: 28).scaleEffect(isDown ? 1 : 1.25).position(place)
    }
}

/// The right end of the menu bar with the icon of Kanten.
private struct MenuBarDrawing: View {
    var body: some View {
        HStack(spacing: 16) {
            Image(nsImage: AppDelegate.symbol).renderingMode(.template)
                .padding(8).overlay(Circle().strokeBorder(.primary.opacity(0.9), lineWidth: 1).frame(width: 40, height: 40))
            Image(systemName: "wifi"); Image(systemName: "battery.75percent"); Image(systemName: "magnifyingglass"); Text("9:41")
        }
        .font(type(14))
        .padding(.leading, 48).padding(.trailing, 16).frame(height: 56)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.primary.opacity(0.3), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

final class IntroductionWindow: NSObject, NSWindowDelegate {
    private(set) var model: IntroductionModel?
    private var window: NSWindow?
    /// Called once when people finish or close the introduction.
    var finished: (IntroductionModel) -> Void = { _ in }
    var isOpen: Bool { window != nil }

    func show(settings: SettingsModel, hasTrackpad: Bool, onlyInstall: Bool = false, openSettings: @escaping () -> Void) {
        if window == nil {
            let m = IntroductionModel(settings: settings, onlyInstall: onlyInstall)
            m.hasTrackpad = hasTrackpad
            m.openSettings = openSettings
            m.close = { [weak self] in self?.window?.close() }
            model = m
            window = SettingsWindow.window(with: NSHostingController(rootView: IntroductionView(model: m)))
            window?.delegate = self
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ n: Notification) {
        guard let m = model else { return }
        window = nil; model = nil
        finished(m)
    }
}
