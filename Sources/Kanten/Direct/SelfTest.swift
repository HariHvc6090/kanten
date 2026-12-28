import AppKit
import KantenCore

/// `Kanten --selftest`: feeds in artificial fingers, measures on the real hardware and puts everything back.
@MainActor
enum SelfTest {
    private static var passed = true
    private static func check(_ name: String, _ ok: Bool, _ more: String = "") {
        print(ok ? "ok    " : "FAILED", name, more)
        if !ok { passed = false }
    }

    static func run() async -> Bool {
        let c = Controller()
        let found = c.trackpad.start()
        c.mapping = .standard
        check("trackpad found", found, "\(c.trackpad.geometry.width) x \(c.trackpad.geometry.height) mm")
        for strength in Clicker.Strength.allCases where strength != .off {
            check("haptic motor, \(strength.rawValue)", c.clicker.test(strength))
            try? await Task.sleep(for: .milliseconds(150))
        }
        c.trackpad.stop()  // only artificial fingers from here on, real ones would interfere
        c.trackpad.process([], time: 0)  // a real finger that was still down would block the first swipe

        // Every slider once on its usual edge and once on another one.
        var swapped = Mapping()
        swapped[.left] = .volume; swapped[.top] = .keyboardLight; swapped[.bottom] = .display; swapped[.right] = .microphone
        for (name, mapping) in [("standard", Mapping.standard), ("swapped", swapped)] {
            c.mapping = mapping
            for edge in Edge.allCases where ![.scrub, .off].contains(mapping[edge]) { await checkSlider(c, edge, name) }
        }
        c.mapping = .standard
        await checkMute(c)
        await checkMedia(c)
        for (name, path) in [("Mission Control", "/System/Applications/Mission Control.app"), ("Screenshot", "/System/Applications/Utilities/Screenshot.app")] {
            check("\(name) exists", FileManager.default.fileExists(atPath: path))
        }
        check("lock function exists", dlsym(dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_NOW), "SACLockScreenImmediate") != nil)
        c.media.finish()
        print("info   login item on first launch:", AppDelegate.isInApplications ? "yes, app is in Applications" : "no, app is somewhere else")
        checkPreferences()
        return passed
    }

    private static func checkSlider(_ c: Controller, _ edge: Edge, _ mapping: String) async {
        let control = c.mapping[edge], slider = c.adjustable(for: control), name = "\(control.rawValue), \(edge.rawValue) (\(mapping))"
        guard let before = slider.read() else { return check(name, false, slider.hint) }
        // Turn the volume down if possible. If it is low already, only a little bit up.
        let isVolume = control == .volume, direction = before > (isVolume ? 0.1 : 0.5) ? -1.0 : 1.0
        let way = (isVolume && direction > 0 ? 0.13 : 0.35) / Preferences.shared.speed.factor
        await FakeFingers.swipe(c, edge, direction * way)
        let middle = slider.read() ?? -1
        await FakeFingers.swipe(c, edge, -direction * way)
        let after = slider.read() ?? -1
        slider.set(before)
        check(name, (middle - before) * direction > (direction < 0 ? min(0.2, before * 0.8) : 0.05) && abs(after - before) < 0.12,
              String(format: "%.2f -> %.2f -> %.2f", before, middle, after))
    }

    private static func checkMute(_ c: Controller) async {
        let before = c.volume.isMuted
        await FakeFingers.doubleTap(c, .topRight)
        let middle = c.volume.isMuted
        await FakeFingers.doubleTap(c, .topRight)
        check("top right corner: mute", before != nil && middle == before.map { !$0 } && c.volume.isMuted == before)
        let microphone = c.microphone.isMuted, level = c.microphone.read()
        let first = c.microphone.toggleMute(), second = c.microphone.toggleMute()
        check("mute microphone", microphone != nil && first == microphone.map { !$0 } && second == microphone && c.microphone.read() == level)
    }

    private static func checkMedia(_ c: Controller) async {
        let before = await query(c)
        check("media helper answers", before != nil)
        // Never scrub what somebody is listening to or watching, only the test source.
        guard before?.title == "Kantentest" else { return print("open   scrubbing and pause (test source is not playing)") }
        await FakeFingers.swipe(c, .bottom, 0.5 / Preferences.shared.speed.factor)
        try? await Task.sleep(for: .seconds(1))
        let after = await query(c)
        check("scrubbing", (after?.time ?? 0) - (before?.time ?? 0) > 100, "\(timecode(before?.time ?? 0)) -> \(timecode(after?.time ?? 0)) of \(timecode(after?.duration ?? 0))")
        await FakeFingers.doubleTap(c, .topLeft)
        try? await Task.sleep(for: .milliseconds(700))
        let paused = await query(c)
        check("top left corner: pause", after?.rate == 1 && paused?.title == "Kantentest" && paused?.rate == 0)
    }

    private static func checkPreferences() {
        let p = Preferences.shared, all = p.mappings, test = "kanten.selftest"
        func choice<T: CaseIterable & Equatable>(_ name: String, _ path: ReferenceWritableKeyPath<Preferences, T>) {
            let before = p[keyPath: path]
            let ok = T.allCases.allSatisfy { p[keyPath: path] = $0; return p[keyPath: path] == $0 }
            p[keyPath: path] = before
            check("setting: \(name)", ok && p[keyPath: path] == before)
        }
        choice("clicks", \.clickStrength); choice("spacing", \.clickSpacing); choice("edge width", \.edgeWidth)
        choice("speed", \.speed); choice("hold key", \.holdKey); choice("language", \.language)
        var own = Mapping.standard
        own[.left] = .volume; own.isOn = false
        p.mappings[test] = own
        let onlyThere = p.mapping(for: test) == own && p.mapping(for: "other") == all[""]
        p.mappings[test] = nil
        check("own setup per app", onlyThere && p.mappings == all)

        let d = AppDelegate(), menu = NSMenu(), isOn = p.isOn, language = p.language
        func press() { d.menuNeedsUpdate(menu); menu.performActionForItem(at: 0) }
        press()
        let toggled = p.isOn != isOn
        press()
        check("menu on / off", toggled && p.isOn == isOn)
        let titles = Language.allCases.map { p.language = $0; d.menuNeedsUpdate(menu); return menu.items.last!.title }
        p.language = language
        check("menu in both languages", titles == ["Quit", "Beenden"] && p.language == language)
    }

    private static func query(_ c: Controller) async -> NowPlaying? {
        await withCheckedContinuation { k in c.media.query { k.resume(returning: $0) } }
    }
}
