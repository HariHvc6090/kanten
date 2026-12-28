import AppKit
import CoreAudio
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
        var more = Mapping()
        more[.top] = .alertVolume; more[.left] = .warmth
        let warm = (isOn: c.warmth.isOn, strength: c.warmth.strength)
        for (name, mapping) in [("standard", Mapping.standard), ("swapped", swapped), ("more", more)] {
            c.mapping = mapping
            for edge in Edge.allCases where ![.scrub, .off].contains(mapping[edge]) { await checkSlider(c, edge, name) }
        }
        if let strength = warm.strength { c.warmth.setStrength(strength) }
        if let isOn = warm.isOn { c.warmth.turn(on: isOn) }
        check("Night Shift as before", c.warmth.isOn == warm.isOn && abs((c.warmth.strength ?? 0) - (warm.strength ?? 0)) < 0.01, "\(warm.isOn == true ? "on" : "off"), \(warm.strength ?? -1)")
        c.mapping = .standard
        await checkMute(c)
        await checkJump(c)
        await checkDial(c)
        await checkCleaning(c)
        await checkCalls(c)
        checkOutput()
        await checkSwitchingApps(c)
        await checkKeys(c)
        await checkScrolling(c)
        await checkWindows()
        checkMonitors()
        await checkAppVolume(c)
        await checkClipboard()
        checkIntroduction()
        checkInstaller()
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
        var used: Tour.Step?
        c.onUse = { used = $0 }
        await FakeFingers.swipe(c, edge, direction * way)
        let middle = slider.read() ?? -1
        await FakeFingers.swipe(c, edge, -direction * way)
        let after = slider.read() ?? -1
        slider.set(before)
        check(name, used == .edge(edge) && (middle - before) * direction > (direction < 0 ? min(0.2, before * 0.8) : 0.05) && abs(after - before) < 0.12,
              String(format: "%.2f -> %.2f -> %.2f", before, middle, after))
    }

    private static func checkMute(_ c: Controller) async {
        let before = c.volume.isMuted
        await FakeFingers.doubleTap(c, .topRight)
        let middle = c.volume.isMuted
        await FakeFingers.doubleTap(c, .topRight)
        check("top right corner: mute", before != nil && middle == before.map { !$0 } && c.volume.isMuted == before)
        if before == false, let level = c.volume.read(), level > 0.1, c.volume.toggleMute() == true {
            c.volume.set(level - 0.05)
            let down = c.volume.isMuted
            c.volume.set(level)
            check("muted: down stays muted, up unmutes", down == true && c.volume.isMuted == false)
        }
        let microphone = c.microphone.isMuted, level = c.microphone.read()
        let first = c.microphone.toggleMute(), second = c.microphone.toggleMute()
        check("mute microphone", microphone != nil && first == microphone.map { !$0 } && second == microphone && c.microphone.read() == level)
    }

    private static func checkKeys(_ c: Controller) async {
        guard Permissions.keys, let trap = EventTrap() else { return print("open   tabs, zoom, undo (Accessibility is not allowed here)") }
        defer { trap.stop(); c.mapping = .standard }
        for (control, forward, back) in [(Control.tabs, (48, CGEventFlags.maskControl), (48, [.maskControl, .maskShift])),
                                         (.zoom, (69, .maskCommand), (78, .maskCommand)),
                                         (.undo, (Int(Keyboard.code(for: "z") ?? 0), [.maskCommand, .maskShift]), (Int(Keyboard.code(for: "z") ?? 0), .maskCommand))] as [(Control, (Int, CGEventFlags), (Int, CGEventFlags))] {
            c.mapping[.bottom] = control
            var ok = true, count = 0
            for (way, expected) in [(0.5, forward), (-0.5, back)] {
                trap.clear()
                await FakeFingers.swipe(c, .bottom, way / Preferences.shared.speed.factor)
                let relevant: CGEventFlags = [.maskCommand, .maskControl, .maskShift, .maskAlternate]
                count = trap.keys.count
                ok = ok && (3...Int(control.stepsPerSwipe! * 0.65)).contains(count) && trap.keys.allSatisfy { $0.code == expected.0 && $0.flags.intersection(relevant) == expected.1 }
            }
            check("\(control.rawValue): the right keys in both directions", ok, "\(count) steps")
        }
    }

    /// On a clipboard of its own, the real one stays as it is.
    private static func checkClipboard() async {
        let board = NSPasteboard(name: .init("kanten.selftest")), history = ClipboardHistory(board: board)
        defer { board.releaseGlobally() }
        func copy(_ text: String, extra: String? = nil) {
            board.clearContents()
            board.setString(text, forType: .string)
            if let extra { board.setString("", forType: .init(extra)) }
            history.look()
        }
        copy("one")
        guard history.isAllowed else { return print("open   clipboard (macOS does not allow it here)") }
        copy("two\nlines"); copy("secret", extra: "org.nspasteboard.ConcealedType"); copy("one")
        let kept = history.clips.map(\.title)
        if let last = history.clips.last { history.use(last) }
        let restored = board.string(forType: .string)
        for i in 0..<30 { copy("number \(i)") }
        check("clipboard: order, no passwords, back again", kept == ["one", "two"] && restored == "two\nlines" && history.clips.count == ClipboardHistory.limit && !history.clips.contains { $0.title == "secret" })

        guard Permissions.keys, let trap = EventTrap() else { return print("open   pasting (Accessibility is not allowed here)") }
        Keyboard.press("v", with: .maskCommand)
        try? await Task.sleep(for: .milliseconds(200))
        check("paste presses ⌘V", trap.keys.count == 1 && trap.keys[0].code == Int(Keyboard.code(for: "v") ?? 0) && trap.keys[0].flags.contains(.maskCommand))
        trap.stop()
    }

    private static func checkAppVolume(_ c: Controller) async {
        // The math on its own: stereo in, stereo out, half as loud.
        func buffer(_ values: [Float], _ work: (UnsafeMutablePointer<AudioBufferList>) -> Void) -> [Float] {
            var v = values
            v.withUnsafeMutableBytes { raw in
                var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 2, mDataByteSize: UInt32(raw.count), mData: raw.baseAddress))
                work(&list)
            }
            return v
        }
        var result: [Float] = []
        _ = buffer([1, -1, 0.5, -0.5]) { input in result = buffer([9, 9, 9, 9]) { SoundRoute.pass(input, $0, from: 0.5, to: 0.5) } }
        check("app volume: half as loud", result == [0.5, -0.5, 0.25, -0.25])

        // An app that plays something must be found, and without the permission nothing may change.
        let player = Process(), file = FileManager.default.temporaryDirectory.appendingPathComponent("kanten-selftest.wav")
        defer { try? FileManager.default.removeItem(at: file) }
        var wav = Data("RIFF".utf8)
        func number<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0) } }
        number(UInt32(36 + 88_200)); wav.append(Data("WAVEfmt ".utf8)); number(UInt32(16)); number(UInt16(1)); number(UInt16(1)); number(UInt32(44_100)); number(UInt32(88_200))
        number(UInt16(2)); number(UInt16(16)); wav.append(Data("data".utf8)); number(UInt32(88_200)); wav.append(Data(count: 88_200))
        try? wav.write(to: file)
        player.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
        player.arguments = [file.path]
        try? player.run()
        var found = false
        for _ in 0..<10 where !found { try? await Task.sleep(for: .milliseconds(80)); found = !AppVolume.processes(of: player.processIdentifier).isEmpty }
        player.terminate()
        check("app volume: finds the sound of an app", found)
    }

    private static func checkMonitors() {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &n)
        let external = ids.prefix(Int(n)).filter { CGDisplayIsBuiltin($0) == 0 }
        guard !external.isEmpty else { return print("open   external monitors (none is connected)") }
        for id in external {
            guard let monitor = ExternalDisplay.find(id), let before = monitor.read() else { print("open   monitor \(id) does not answer over DDC/CI"); continue }
            monitor.set(before > 0.5 ? before - 0.2 : before + 0.2)
            usleep(400_000)
            let middle = ExternalDisplay.find(id)?.ask() ?? -1
            monitor.set(before)
            usleep(400_000)
            check("external monitor \(id)", abs(middle - before) > 0.15 && abs((monitor.ask() ?? -1) - before) < 0.02, String(format: "%.2f -> %.2f", before, middle))
        }
    }

    /// `Kanten --testwindow`: a window the self-test may move, in a process of its own.
    static func showTestWindow() {
        let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 500, height: 400), styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false)
        w.title = "Kanten self-test"
        app.setActivationPolicy(.regular)
        w.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { exit(0) }
        withExtendedLifetime(w) { app.run() }
    }
    private static func checkWindows() async {
        guard Permissions.keys else { return print("open   moving windows (Accessibility is not allowed here)") }
        let other = Process()
        other.executableURL = Bundle.main.executableURL
        other.arguments = ["--testwindow"]
        guard (try? other.run()) != nil else { return check("moving windows", false, "no test window") }
        defer { other.terminate() }
        var window: AXUIElement?, running: NSRunningApplication?
        for _ in 0..<20 where window == nil {
            try? await Task.sleep(for: .milliseconds(250))
            running = NSRunningApplication(processIdentifier: other.processIdentifier)
            window = running.flatMap(WindowTiler.window)
        }
        guard let window, let running, let before = WindowTiler.frame(of: window), let screen = NSScreen.main?.visibleFrame else { return check("moving windows", false, "no test window") }
        let tiler = WindowTiler()
        func put(_ place: WindowTiler.Place) -> (WindowTiler.Answer, CGRect) { (tiler.put(place, in: running), WindowTiler.frame(of: window) ?? .zero) }
        let left = put(.left), right = put(.right), full = put(.full), back = put(.full)
        check("window left, right, full and back", left.0 == .done && right.0 == .done && full.0 == .done && back.0 == .back
            && abs(left.1.minX - screen.minX) < 3 && abs(left.1.width - screen.width / 2) < 3 && abs(right.1.maxX - screen.maxX) < 3 && abs(right.1.width - screen.width / 2) < 3
            && abs(full.1.width - screen.width) < 3 && abs(full.1.height - screen.height) < 3 && back.1 == before, "\(left.0) \(right.0) \(full.0) \(back.0)")
    }

    private static func checkScrolling(_ c: Controller) async {
        guard Permissions.keys, let trap = EventTrap() else { return print("open   scrolling (Accessibility is not allowed here)") }
        defer { trap.stop(); c.mapping = .standard }
        c.mapping[.right] = .scroll; c.mapping[.bottom] = .scroll
        let way = 0.4 / Preferences.shared.speed.factor
        await FakeFingers.swipe(c, .right, -way)
        let down = trap.scrolled
        trap.clear()
        await FakeFingers.swipe(c, .bottom, way)
        let right = trap.scrolled
        check("scroll down and to the right", down.y < -700 && down.x == 0 && right.x < -700 && right.y == 0, "\(Int(down.y)), \(Int(right.x))")
    }

    private static func checkSwitchingApps(_ c: Controller) async {
        let apps = c.recentApps.all, front = NSWorkspace.shared.frontmostApplication
        guard apps.count > 1, let front, apps[0] == front else { return print("open   switching apps (only one app is open)") }
        c.mapping[.bottom] = .switchApps
        await FakeFingers.swipe(c, .bottom, 0.12 / Preferences.shared.speed.factor)
        try? await Task.sleep(for: .seconds(1))
        let there = NSWorkspace.shared.frontmostApplication
        await FakeFingers.swipe(c, .bottom, -0.12 / Preferences.shared.speed.factor)
        try? await Task.sleep(for: .seconds(1))
        let back = NSWorkspace.shared.frontmostApplication
        c.mapping = .standard
        check("switch to the last app and back", there != front && back == front, "\(apps.count) apps")
    }

    private static func checkOutput() {
        guard let before = AudioOutput.current else { return check("audio output", false) }
        // With virtual devices, so there is something to switch to.
        let all = AudioOutput.devices(withVirtual: true)
        guard all.count > 1 else { return print("open   switching the audio output (only one device)") }
        let new = AudioOutput.next(in: all), now = AudioOutput.current
        let back = AudioOutput.use(before)
        check("switch the audio output and back", new != nil && now == new?.id && now != before && back && AudioOutput.current == before, "\(all.count) devices")
    }

    /// Uses the display, so nothing gets louder.
    private static func checkJump(_ c: Controller) async {
        let before = Preferences.shared.edgeTap, finger = Finger(id: 1, x: 0.99, y: 0.5)
        guard let start = c.display.read(), abs(start - 0.5) > 0.05 else { return print("open   double tap on an edge (display is at 50% already)") }
        Preferences.shared.edgeTap = .half
        c.trackpad.apply()
        await FakeFingers.doubleTap(c, finger)
        let there = c.display.read() ?? 0
        await FakeFingers.doubleTap(c, finger)
        let back = c.display.read() ?? 0
        Preferences.shared.edgeTap = .off
        c.trackpad.apply()
        await FakeFingers.doubleTap(c, finger)
        check("double tap on an edge: 50% and back", abs(there - 0.5) < 0.03 && abs(back - start) < 0.03 && abs((c.display.read() ?? 0) - start) < 0.03,
              String(format: "%.2f -> %.2f -> %.2f", start, there, back))
        Preferences.shared.edgeTap = before
        c.trackpad.apply()
    }

    /// Without switching on microphone or camera: only whether macOS answers, and quickly enough while a finger is coming down.
    private static func checkCalls(_ c: Controller) async {
        _ = CallDetector.isInCall
        let start = ProcessInfo.processInfo.systemUptime, inCall = CallDetector.isInCall, time = ProcessInfo.processInfo.systemUptime - start
        let before = (isOn: Preferences.shared.guardInCalls, muted: c.volume.isMuted)
        Preferences.shared.guardInCalls = true
        await FakeFingers.doubleTap(c, .topRight)
        let reacted = c.volume.isMuted != before.muted
        if reacted { await FakeFingers.doubleTap(c, .topRight) }
        Preferences.shared.guardInCalls = before.isOn
        check("calls: corners react only outside of them", reacted == !inCall && time < 0.01 && c.volume.isMuted == before.muted, String(format: "in a call: %@, %.1f ms", inCall ? "yes" : "no", time * 1000))
    }

    private static func checkCleaning(_ c: Controller) async {
        await FakeFingers.waitForQuiet()
        let before = c.volume.read(), front = NSWorkspace.shared.frontmostApplication
        c.mapping[.topRight] = .clean
        await FakeFingers.doubleTap(c, .topRight)
        let isOn = c.cleaning.isOn
        await FakeFingers.swipe(c, .top, -0.2)
        let rests = c.volume.read() == before
        c.cleaning.stop()
        c.mapping = .standard
        try? await Task.sleep(for: .milliseconds(700))
        await FakeFingers.swipe(c, .right, 0.05); await FakeFingers.swipe(c, .right, -0.05)
        check("cleaning mode: edges rest, then everything as before", isOn && rests && !c.cleaning.isOn && NSApp.presentationOptions.isEmpty && NSWorkspace.shared.frontmostApplication == front)
    }

    private static func checkDial(_ c: Controller) async {
        let before = Preferences.shared.dial
        guard let start = c.display.read() else { return check("dial", false) }
        Preferences.shared.dial = .display
        c.trackpad.apply()
        let sign = start > 0.5 ? -1.0 : 1
        await FakeFingers.dial(c, turns: sign * 0.6 / Preferences.shared.speed.factor)
        let turned = c.display.read() ?? start
        try? await Task.sleep(for: .seconds(DialRecognizer.patience + 0.6))
        await FakeFingers.swipe(c, .right, sign * 0.1)  // an edge again
        let after = c.display.read() ?? start
        c.display.set(start)
        Preferences.shared.dial = before
        c.trackpad.apply()
        check("dial: circles, then back to normal", (turned - start) * sign > 0.2 && (after - turned) * sign > 0.03, String(format: "%.2f -> %.2f -> %.2f", start, turned, after))
    }

    private static func checkIntroduction() {
        let m = IntroductionModel(settings: SettingsModel(), isInstalled: true)
        var closed = false
        m.close = { closed = true }
        let first = m.page == .welcome
        m.didUse(.edge(.top))  // does not count before the page for trying out
        m.next()
        let ignored = m.tour.done.isEmpty
        m.tour.steps.forEach(m.didUse)
        let tried = m.tour.isFinished && m.justDone == m.tour.steps.last
        m.next(); let asks = m.page == .login
        m.next(); let ends = m.page == .done && !m.canGoBack
        m.next()
        check("introduction from start to end", first && ignored && tried && asks && ends && closed && !m.hasAnsweredLogin)
        check("introduction outside of Applications", IntroductionModel(settings: SettingsModel(), isInstalled: false).pages == [.install, .welcome, .tryOut, .done]
            && IntroductionModel(settings: SettingsModel(), isInstalled: false, onlyInstall: true).pages == [.install])
    }

    /// Installs into a temporary folder, twice, from a copy that is marked like a download.
    private static func checkInstaller() {
        let files = FileManager.default, root = files.temporaryDirectory.appendingPathComponent("kanten-selftest-\(UUID().uuidString)")
        defer { try? files.removeItem(at: root) }
        let download = root.appendingPathComponent("Download/Kanten.app"), folder = root.appendingPathComponent("Applications")
        func isMarked(_ url: URL) -> Bool { getxattr(url.path, "com.apple.quarantine", nil, 0, 0, 0) >= 0 }
        do {
            for f in [download.deletingLastPathComponent(), folder] { try files.createDirectory(at: f, withIntermediateDirectories: true) }
            try files.copyItem(at: Bundle.main.bundleURL, to: download)
            let binary = "Contents/MacOS/Kanten", mark = "0181;00000000;Test;"
            for url in [download, download.appendingPathComponent(binary)] { setxattr(url.path, "com.apple.quarantine", mark, mark.utf8.count, 0, 0) }
            var ok = isMarked(download)
            for _ in 1...2 {
                let place = try Installer.install(download, into: folder)
                var code: SecStaticCode?
                SecStaticCodeCreateWithPath(place as CFURL, [], &code)
                ok = ok && place.path == folder.path + "/Kanten.app" && !isMarked(place) && !isMarked(place.appendingPathComponent(binary))
                    && code.map { SecStaticCodeCheckValidity($0, SecCSFlags(rawValue: kSecCSStrictValidate), nil) } == errSecSuccess
            }
            let left = try files.contentsOfDirectory(atPath: folder.path)
            check("puts itself into a folder, also over an old version", ok && left == ["Kanten.app"], left == ["Kanten.app"] ? "" : "\(left)")
        } catch { check("puts itself into a folder", false, "\(error)") }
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
        choice("start", \.startZone); choice("palm guard", \.palmGuard); choice("double tap", \.edgeTap)
        choice("speed", \.speed); choice("hold key", \.holdKey); choice("language", \.language)
        var own = Mapping.standard
        own[.left] = .volume; own.isOn = false
        p.mappings[test] = own
        let onlyThere = p.mapping(for: test) == own && p.mapping(for: "other") == all[""]
        p.mappings[test] = nil
        check("own setup per app", onlyThere && p.mappings == all)

        let model = SettingsModel(), speed = p.speed
        p.speed = speed == .fast ? .slow : .fast
        let changed = p.speed
        model.reset()
        let isStandard = p.speed == .normal && p.mappings == ["": .standard] && p.dial == .off
        if let before = model.beforeReset { model.undoReset(before) }
        check("standard and undo", isStandard && p.speed == changed && p.mappings == all && model.beforeReset == nil)
        p.speed = speed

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
