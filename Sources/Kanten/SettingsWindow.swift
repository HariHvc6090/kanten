import AppKit
import Combine
import KantenCore
import ServiceManagement
import SwiftUI

/// Keeps the window and the saved settings in sync.
final class SettingsModel: ObservableObject {
    let prefs = Preferences.shared
    /// "" = everywhere, otherwise the bundle identifier of an app.
    @Published var target = ""
    @Published var shortcuts: [String] = []
    @Published var launchesAtLogin = SMAppService.mainApp.status == .enabled
    /// To try out the click strength.
    var tryClick: (Clicker.Strength) -> Void = { _ in }

    var mapping: Mapping {
        get { prefs.mapping(for: target) }
        set { beforeReset = nil; objectWillChange.send(); prefs.mappings[target] = newValue }
    }
    /// Only if it suits the app and is not in use yet.
    var suggestion: Mapping? {
        guard !target.isEmpty, let s = Mapping.suggestion(for: target, basedOn: prefs.mapping(for: nil)), s != mapping else { return nil }
        return s
    }
    var lacksPermission: Bool { !Permissions.keys && (prefs.dial.pressesKeys || prefs.mappings.values.contains(where: \.pressesKeys)) }
    var apps: [String] { prefs.mappings.keys.filter { !$0.isEmpty }.sorted { SettingsModel.name($0) < SettingsModel.name($1) } }

    func binding<T>(_ path: ReferenceWritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { self.prefs[keyPath: path] }, set: { self.beforeReset = nil; self.objectWillChange.send(); self.prefs[keyPath: path] = $0 })
    }
    /// What was set before "Restore standard", as long as the window is open and nothing else was changed.
    @Published private(set) var beforeReset: [String: Any]?
    func reset() { target = ""; beforeReset = prefs.reset() }
    func undoReset(_ before: [String: Any]) { beforeReset = nil; prefs.restore(before) }

    static func name(_ identifier: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) else { return identifier }
        return url.deletingPathExtension().lastPathComponent
    }
    func add(_ identifier: String) {
        if prefs.mappings[identifier] == nil { prefs.mappings[identifier] = prefs.mapping(for: nil) }
        target = identifier
    }
    func remove() {
        guard !target.isEmpty else { return }
        let old = target
        target = ""
        prefs.mappings[old] = nil
    }
    static func chooseApp() -> URL? {
        let p = NSOpenPanel()
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowedContentTypes = [.application]
        p.prompt = tr("Choose", "Auswählen")
        return p.runModal() == .OK ? p.url : nil
    }
    func setLaunchesAtLogin(_ on: Bool) {
        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch { SMAppService.openSystemSettingsLoginItems() }
        // Switched off in System Settings before: only the person can switch it on again, there.
        if on, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }
}

private func type(_ size: CGFloat) -> Font { .system(size: size, weight: .light, design: .monospaced) }

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @Environment(\.colorScheme) private var scheme
    /// The answer is given in System Settings, so look again once a second.
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()
    private var paper: Color { scheme == .dark ? Color(white: 0.09) : .white }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            header
            trackpad
            if model.lacksPermission { permission }
            Divider()
            rules
            footer
        }
        .padding(24)
        .frame(width: 640)
        .font(type(12))
        .background(paper)
        .task { model.shortcuts = await SystemActions.shortcuts() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Kanten").font(type(22))
            Spacer()
            if let suggestion = model.suggestion {
                Button(tr("Use suggestion", "Vorschlag nehmen")) { model.mapping = suggestion }
                    .help(suggestion.activeEdges.sorted { $0.rawValue < $1.rawValue }.map { "\($0.name): \(suggestion[$0].name)" }.joined(separator: "\n"))
            }
            if !model.target.isEmpty {
                Toggle(tr("On here", "Hier an"), isOn: Binding(get: { model.mapping.isOn }, set: { model.mapping.isOn = $0 })).toggleStyle(.checkbox)
                Button(tr("Remove", "Entfernen")) { model.remove() }
                    .help(tr("Afterwards the setup for everywhere applies here again.", "Danach gilt hier wieder die Belegung für überall."))
            }
            Text(tr("Applies to", "Gilt für"))
            Menu(model.target.isEmpty ? tr("Everywhere", "Überall") : SettingsModel.name(model.target)) {
                Button(tr("Everywhere", "Überall")) { model.target = "" }
                ForEach(model.apps, id: \.self) { a in Button(SettingsModel.name(a)) { model.target = a } }
                Divider()
                Button(tr("Add app …", "Programm hinzufügen …")) {
                    if let url = SettingsModel.chooseApp(), let id = Bundle(url: url)?.bundleIdentifier { model.add(id) }
                }
            }
            .fixedSize()
        }
    }

    private var permission: some View {
        HStack(spacing: 16) {
            Image(systemName: "exclamationmark.circle")
            Text(tr("Your setup presses keys for you. macOS asks for the permission “Accessibility” for that.", "Deine Belegung drückt Tasten für dich. Dafür verlangt macOS die Freigabe „Bedienungshilfen“."))
                .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(tr("Allow …", "Erlauben …")) { Permissions.requestKeys() }
        }
        .onReceive(clock) { _ in model.objectWillChange.send() }
    }

    private var trackpad: some View {
        let m = model.mapping
        return ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.primary.opacity(0.3), lineWidth: 0.5)
            ForEach(Edge.allCases, id: \.self) { e in
                Capsule().fill(.primary.opacity(m[e] == .off ? 0.12 : 0.9))
                    .frame(width: e.isHorizontal ? 220 : 3, height: e.isHorizontal ? 3 : 120)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: [.bottom: .bottom, .top: .top, .left: .leading, .right: .trailing][e]!)
                    .padding(6)
            }
            VStack {
                HStack { menu(for: Corner.topLeft); Spacer(); menu(for: Edge.top); Spacer(); menu(for: Corner.topRight) }
                Spacer()
                HStack {
                    menu(for: Edge.left)
                    Spacer()
                    Text(explanation)
                        .multilineTextAlignment(.center).lineSpacing(4).opacity(0.6)
                    Spacer()
                    menu(for: Edge.right)
                }
                Spacer()
                HStack { menu(for: Corner.bottomLeft); Spacer(); menu(for: Edge.bottom); Spacer(); menu(for: Corner.bottomRight) }
            }
            .padding(20)
        }
        .frame(height: 300)
        .opacity(m.isOn ? 1 : 0.35)
        .disabled(!m.isOn)
    }
    private var explanation: String {
        let text = tr("Edge: slide one finger\nCorner: double-tap\nwith ⇧ four times as fine", "Kante: ein Finger entlang\nEcke: doppelt tippen\nmit ⇧ viermal so fein")
        return model.mapping.uses(.volume) && model.prefs.holdKey != .fn ? text + tr("\nvolume with fn: only this app", "\nLautstärke mit fn: nur dieses Programm") : text
    }
    private func menu(for edge: Edge) -> some View {
        Menu(model.mapping[edge].name) {
            ForEach(Control.groups, id: \.self) { group in
                Section {
                    ForEach(group.filter(SystemActions.controls.contains), id: \.self) { c in
                        Toggle(c.name, isOn: Binding(get: { model.mapping[edge] == c }, set: { _ in model.mapping[edge] = c }))
                    }
                }
            }
        }
        .fixedSize()
        .accessibilityLabel(tr("Edge", "Kante") + " \(edge.name): \(model.mapping[edge].name)")
    }
    private func menu(for corner: Corner) -> some View {
        Menu(model.mapping[corner].name) {
            ForEach(Action.groups, id: \.self) { group in
                Section {
                    ForEach(group.filter(SystemActions.actions.contains), id: \.self) { a in
                        Toggle(a.name, isOn: Binding(get: { model.mapping[corner] == a }, set: { _ in model.mapping[corner] = a }))
                    }
                }
            }
            Divider()
            Menu(tr("Shortcut", "Kurzbefehl")) {
                if model.shortcuts.isEmpty {
                    Text(tr("No shortcuts found", "Keine Kurzbefehle gefunden"))
                }
                ForEach(model.shortcuts, id: \.self) { s in Button(s) { model.mapping[corner] = .shortcut(s) } }
            }
            Button(tr("Open app …", "Programm öffnen …")) { if let url = SettingsModel.chooseApp() { model.mapping[corner] = .app(url.path) } }
        }
        .frame(maxWidth: 170, alignment: corner.isLeft ? .leading : .trailing)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(tr("Corner", "Ecke") + " \(corner.name): \(model.mapping[corner].name)")
    }

    private var rules: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
            GridRow {
                label(tr("Clicks", "Klicken"))
                picker(model.binding(\.clickStrength), Clicker.Strength.allCases) { $0.name }
                    .onChange(of: model.prefs.clickStrength) { _, new in model.tryClick(new) }
                label(tr("Spacing", "Abstand"))
                picker(model.binding(\.clickSpacing), ClickSpacing.allCases) { $0.name }.disabled(model.prefs.clickStrength == .off)
            }
            GridRow {
                label(tr("Speed", "Tempo")); picker(model.binding(\.speed), Speed.allCases) { $0.name }
                label(tr("Reacts", "Reagiert")); picker(model.binding(\.holdKey), HoldKey.allCases) { $0.name }
            }
            GridRow {
                label(tr("Edge", "Rand")); picker(model.binding(\.edgeWidth), EdgeWidth.allCases) { $0.name }
                label(tr("Start", "Beginn")); picker(model.binding(\.startZone), StartZone.allCases) { $0.name }
                    .help(tr("Where on an edge a swipe may begin", "Wo auf einer Kante das Wischen beginnen darf"))
            }
            GridRow {
                label(tr("Palm guard", "Handballen")); picker(model.binding(\.palmGuard), PalmGuard.allCases) { $0.name }
                    .help(tr("Strict: shorter contacts count as a palm, and after typing the edges rest longer", "Streng: schon kleinere Auflagen gelten als Handballen, und nach dem Tippen ruhen die Kanten länger"))
                label(tr("Double tap", "Doppeltipp")); picker(model.binding(\.edgeTap), EdgeTap.allCases) { $0.name }
                    .help(tr("Double-tap an edge to jump to this value, again to go back", "Kante doppelt tippen springt auf diesen Wert, noch einmal geht es zurück"))
            }
            GridRow {
                label(tr("Dial", "Drehrad")); picker(model.binding(\.dial), SystemActions.dials) { $0.name }
                    .help(tr("Swipe diagonally out of a corner, then circle with one finger", "Schräg aus einer Ecke wischen, dann mit einem Finger kreisen"))
                label(tr("In calls", "Im Anruf"))
                Toggle(tr("corners only with fn", "Ecken nur mit fn"), isOn: model.binding(\.guardInCalls)).toggleStyle(.checkbox)
            }
            GridRow {
                label(tr("Language", "Sprache")); picker(model.binding(\.language), Language.allCases) { $0.name }
            }
        }
    }
    private func label(_ text: String) -> some View { Text(text).frame(width: 84, alignment: .leading) }
    private func picker<T: Hashable>(_ value: Binding<T>, _ all: [T], width: CGFloat = 188, _ name: @escaping (T) -> String) -> some View {
        Picker("", selection: value) { ForEach(all, id: \.self) { Text(name($0)).tag($0) } }
            .labelsHidden().pickerStyle(.menu).frame(width: width, alignment: .leading)
    }

    private var footer: some View {
        HStack {
            Toggle(tr("Start at login", "Beim Anmelden starten"), isOn: Binding(get: { model.launchesAtLogin }, set: { model.setLaunchesAtLogin($0) })).toggleStyle(.checkbox)
            Spacer()
            if let before = model.beforeReset {
                Button(tr("Undo", "Rückgängig")) { model.undoReset(before) }
            } else {
                Button(tr("Restore standard", "Standard wiederherstellen")) { model.reset() }
            }
            Text("Version \(AppDelegate.version)").opacity(0.6)
        }
    }
}

final class SettingsWindow {
    let model = SettingsModel()
    private var window: NSWindow?

    func show() {
        if window == nil {
            window = SettingsWindow.window(with: NSHostingController(rootView: SettingsView(model: model)))
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
    static func window(with content: NSViewController) -> NSWindow {
        let w = NSWindow(contentViewController: content)
        w.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        w.title = "Kanten"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        w.center()
        return w
    }
}
