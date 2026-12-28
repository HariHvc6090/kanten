import AppKit
import KantenCore
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var controller: Controller?
    private let settings = SettingsWindow()
    private let introduction = IntroductionWindow()
    private var hasTrackpad = true
    /// The app in front. Kanten itself does not count.
    private var frontApp: NSRunningApplication?

    static let homepage = URL(string: "https://github.com/HariHvc6090/kanten")!
    private static var copy: String { version + " " + Bundle.main.bundlePath }
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }
    static var isInApplications: Bool {
        ["/Applications/", NSHomeDirectory() + "/Applications/"].contains { Bundle.main.bundlePath.hasPrefix($0) }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        // Two of them, e.g. an old version and the new one, would move everything twice.
        for other in NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "") where other != .current { other.terminate() }
        let c = Controller(), prefs = Preferences.shared
        controller = c
        settings.model.tryClick = { [weak c] in c?.clicker.click($0) }
        c.onUse = { [weak self] in self?.introduction.model?.didUse($0) }
        introduction.finished = { [weak self] in self?.finishIntroduction($0) }
        frontApp = NSWorkspace.shared.frontmostApplication
        prefs.changed = { [weak self] in self?.apply() }
        hasTrackpad = c.trackpad.start()
        Log.write("started, trackpad \(hasTrackpad ? "ready" : "missing")")
        c.media.prepare()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.menu = NSMenu()
        item.menu?.delegate = self
        item.button?.image = AppDelegate.symbol
        item.button?.setAccessibilityLabel("Kanten")
        statusItem = item
        apply()

        if !prefs.launchedBefore {
            showIntroduction()
        } else if !AppDelegate.isInApplications, prefs.keptOutside != AppDelegate.copy {
            showIntroduction(onlyInstall: true)
        }
        // macOS ties the login item to the copy that ran last. If that was one from a download, nothing would start next time.
        if AppDelegate.isInApplications, SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.register() }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, app != .current else { return }
            self?.frontApp = app
            self?.apply()
        }
        // After sleep the trackpad sometimes stays silent otherwise.
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.findTrackpad() }
        }
    }
    /// Opening Kanten again while it is running brings up the settings.
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if introduction.isOpen { showIntroduction() } else { settings.show() }
        return false
    }

    private func showIntroduction(onlyInstall: Bool = false) {
        introduction.show(settings: settings.model, hasTrackpad: hasTrackpad, onlyInstall: onlyInstall) { [weak self] in self?.settings.show() }
        apply()
    }
    private func finishIntroduction(_ model: IntroductionModel) {
        let prefs = Preferences.shared
        // Closed early the first time: start at login anyway, so Kanten does not just vanish after a restart.
        // Only from "Applications", otherwise the login item would point nowhere later.
        if !prefs.launchedBefore, !model.hasAnsweredLogin, AppDelegate.isInApplications { model.settings.setLaunchesAtLogin(true) }
        if !AppDelegate.isInApplications { prefs.keptOutside = AppDelegate.copy }
        prefs.launchedBefore = true
        apply()
    }

    /// Quitting closes the introduction too, but that does not mean people are done with it.
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply {
        introduction.finished = { _ in }
        return .terminateNow
    }
    func applicationWillTerminate(_ n: Notification) {
        controller?.trackpad.stop()
        controller?.media.finish()
        controller?.appVolume.finish()
    }

    private func apply() {
        let prefs = Preferences.shared
        // The introduction explains the setup for everywhere, so that one has to apply while it is open.
        controller?.mapping = prefs.mapping(for: introduction.isOpen ? nil : frontApp?.bundleIdentifier)
        statusItem?.button?.appearsDisabled = !prefs.isOn
        // Nobody watches the clipboard unless an edge needs it.
        controller?.clipboard.isOn = prefs.mappings.values.contains { $0.uses(.clipboard) }
    }
    private func findTrackpad() {
        hasTrackpad = controller?.trackpad.start() ?? false
        introduction.model?.hasTrackpad = hasTrackpad
        apply()
    }


    static let symbol: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 14), flipped: false) { r in
            let frame = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: 3, yRadius: 3)
            frame.lineWidth = 1
            NSColor.black.setStroke()
            frame.stroke()
            let line = NSBezierPath()
            line.move(to: NSPoint(x: 5, y: 4)); line.line(to: NSPoint(x: 13, y: 4))
            line.lineWidth = 2; line.lineCapStyle = .round
            line.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()

    func menuNeedsUpdate(_ menu: NSMenu) {
        let prefs = Preferences.shared
        menu.removeAllItems()
        let isMissing = !hasTrackpad
        if isMissing {
            menu.addItem(NSMenuItem(title: tr("No built-in trackpad found", "Kein eingebautes Trackpad gefunden"), action: nil, keyEquivalent: ""))
            menu.addItem(item(tr("Search again", "Noch einmal suchen"), false) { [weak self] in self?.findTrackpad() })
            menu.addItem(.separator())
        }
        menu.addItem(item(tr("Edges are on", "Kanten sind an"), prefs.isOn) { prefs.isOn.toggle() })
        if let id = frontApp?.bundleIdentifier, let name = frontApp?.localizedName {
            let here = prefs.mapping(for: id)
            menu.addItem(item(tr("On in \(name)", "In \(name) an"), here.isOn, isEnabled: prefs.isOn) {
                var new = here
                new.isOn.toggle()
                // On again and otherwise the same as everywhere: no need for an entry of its own any more.
                prefs.mappings[id] = new == prefs.mapping(for: nil) ? nil : new
            })
        }
        menu.addItem(.separator())
        menu.addItem(item(tr("Settings …", "Einstellungen …"), false, key: ",") { [weak self] in self?.settings.show() })
        menu.addItem(item(tr("Introduction …", "Einführung …"), false) { [weak self] in self?.showIntroduction() })
        menu.addItem(item(tr("Clean trackpad", "Trackpad putzen"), false) { [weak self] in self?.controller?.cleaning.start() })
        menu.addItem(item(tr("Check for a new version", "Nach neuer Fassung sehen"), false) { NSWorkspace.shared.open(AppDelegate.homepage.appendingPathComponent("releases")) })
        menu.addItem(.separator())
        menu.addItem(item(tr("Quit", "Beenden"), false, key: "q") { NSApp.terminate(nil) })
    }

    private final class Handler: NSObject {
        let work: () -> Void
        init(_ work: @escaping () -> Void) { self.work = work }
        @objc func run() { work() }
    }
    private func item(_ title: String, _ isChecked: Bool, isEnabled: Bool = true, key: String = "", _ work: @escaping () -> Void) -> NSMenuItem {
        let handler = Handler(work)
        let i = NSMenuItem(title: title, action: isEnabled ? #selector(Handler.run) : nil, keyEquivalent: key)
        i.target = handler
        i.representedObject = handler  // keeps the handler alive
        i.state = isChecked ? .on : .off
        return i
    }
}
