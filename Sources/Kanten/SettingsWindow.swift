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
        set { objectWillChange.send(); prefs.mappings[target] = newValue }
    }
    /// Only if it suits the app and is not in use yet.
    var suggestion: Mapping? {
        guard !target.isEmpty, let s = Mapping.suggestion(for: target, basedOn: prefs.mapping(for: nil)), s != mapping else { return nil }
        return s
    }
    var lacksPermission: Bool { !Permissions.keys && (prefs.dial.pressesKeys || prefs.mappings.values.contains(where: \.pressesKeys)) }
    var apps: [String] { prefs.mappings.keys.filter { !$0.isEmpty }.sorted { SettingsModel.name($0) < SettingsModel.name($1) } }

    func binding<T>(_ path: ReferenceWritableKeyPath<Preferences, T>) -> Binding<T> {
        Binding(get: { self.prefs[keyPath: path] }, set: { self.objectWillChange.send(); self.prefs[keyPath: path] = $0 })
    }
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
                    Text(tr("Edge: slide one finger\nCorner: double-tap\nwith ⇧ four times as fine", "Kante: ein Finger entlang\nEcke: doppelt tippen\nmit ⇧ viermal so fein"))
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
    private func menu(for edge: Edge) -> some View {
        Menu(model.mapping[edge].name) {
            ForEach(SystemActions.controls, id: \.self) { c in
                Toggle(c.name, isOn: Binding(get: { model.mapping[edge] == c }, set: { _ in model.mapping[edge] = c }))
            }
        }
        .fixedSize()
        .accessibilityLabel(tr("Edge", "Kante") + " \(edge.name): \(model.mapping[edge].name)")
    }
    private func menu(for corner: Corner) -> some View {
        Menu(model.mapping[corner].name) {
            ForEach(SystemActions.actions, id: \.self) { a in
                Toggle(a.name, isOn: Binding(get: { model.mapping[corner] == a }, set: { _ in model.mapping[corner] = a }))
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
        Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
            GridRow {
                Text(tr("Clicks", "Klicken"))
                picker(model.binding(\.clickStrength), Clicker.Strength.allCases) { $0.name }
                    .onChange(of: model.prefs.clickStrength) { _, new in model.tryClick(new) }
                picker(model.binding(\.clickSpacing), ClickSpacing.allCases, width: 140) { $0.name }.disabled(model.prefs.clickStrength == .off)
            }
            GridRow { Text(tr("Speed", "Tempo")); picker(model.binding(\.speed), Speed.allCases) { $0.name } }
            GridRow { Text(tr("Edge", "Rand")); picker(model.binding(\.edgeWidth), EdgeWidth.allCases) { $0.name } }
            GridRow { Text(tr("Start", "Beginn")); picker(model.binding(\.startZone), StartZone.allCases) { $0.name } }
            GridRow { Text(tr("Double tap", "Doppeltipp")); picker(model.binding(\.edgeTap), EdgeTap.allCases) { $0.name } }
            GridRow { Text(tr("Dial", "Drehrad")); picker(model.binding(\.dial), SystemActions.dials) { $0.name } }
            GridRow { Text(tr("Palm guard", "Handballen")); picker(model.binding(\.palmGuard), PalmGuard.allCases) { $0.name } }
            GridRow { Text(tr("Reacts", "Reagiert")); picker(model.binding(\.holdKey), HoldKey.allCases) { $0.name } }
            GridRow {
                Text(tr("In calls", "Im Anruf"))
                Toggle(tr("corners only with fn", "Ecken nur mit fn"), isOn: model.binding(\.guardInCalls)).toggleStyle(.checkbox)
            }
            GridRow { Text(tr("Language", "Sprache")); picker(model.binding(\.language), Language.allCases) { $0.name } }
        }
    }
    private func picker<T: Hashable>(_ value: Binding<T>, _ all: [T], width: CGFloat = 170, _ name: @escaping (T) -> String) -> some View {
        Picker("", selection: value) { ForEach(all, id: \.self) { Text(name($0)).tag($0) } }
            .labelsHidden().pickerStyle(.menu).frame(width: width, alignment: .leading)
    }

    private var footer: some View {
        HStack {
            Toggle(tr("Start at login", "Beim Anmelden starten"), isOn: Binding(get: { model.launchesAtLogin }, set: { model.setLaunchesAtLogin($0) })).toggleStyle(.checkbox)
            Spacer()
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
