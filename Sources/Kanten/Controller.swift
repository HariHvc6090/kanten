import AppKit
import KantenCore

/// Connects fingers, sliders, overlay and pointer.
final class Controller {
    let trackpad = Trackpad()
    let display = Display()
    let keyboard = KeyboardLight()
    let volume = AudioLevel(isInput: false)
    let microphone = AudioLevel(isInput: true)
    let alerts = AlertVolume()
    let warmth = Warmth()
    let appVolume = AppVolume()
    let clipboard = ClipboardHistory()
    let media = Media()
    let clicker = Clicker()
    let cleaning = CleaningMode()
    private let overlay = Overlay()
    private let pointer = PointerLock()
    private let catcher = ClickCatcher()
    private let actions: ActionRunner

    var mapping = Mapping.standard { didSet { trackpad.mapping = mapping } }
    /// The introduction wants to know what people try out.
    var onUse: (Tour.Step) -> Void = { _ in }
    /// What the current swipe controls. Stays the same even if another app comes to the front meanwhile.
    private var current = Control.off

    private var level: Level?
    private var applied = -1.0
    private var detent = Detent(value: 0)
    private var way = 0.0
    private var hasChangedTrack = false
    let recentApps = RecentApps()
    /// Something to choose from while sliding. Lifting the finger takes it.
    private struct Selection {
        let titles: [String]
        let icons: [NSImage]
        var choice: Choice
        let take: (Int) -> Void
    }
    private var selection: Selection?
    /// Tabs, zoom and undo. `nil` if the permission is missing.
    private var steps: StepCounter?
    private var scroller: Scroller?
    private var beforeJump: [Control: Double] = [:]

    /// With ⇧ everything is four times as fine.
    private var factor: Double {
        Preferences.shared.speed.factor * (CGEventSource.flagsState(.combinedSessionState).contains(.maskShift) ? 0.25 : 1)
    }

    /// One swipe that scrubs. Movements are collected until we know what is playing.
    private final class Scrub {
        let edge: Edge
        init(_ edge: Edge) { self.edge = edge }
        var scrubber: Scrubber?
        var start = 0.0
        var title: String?
        var collected: [(Double, Double)] = []
        var isOver = false
        var hasFailed = false
        var lastSeek = 0.0
        /// Clicks follow the way of the finger, otherwise a movie would stay silent for minutes.
        var way = 0.0
        var detent = Detent(value: 0, step: Preferences.shared.clickSpacing.fraction)
        /// Set if only the arrow keys work here.
        var arrowKeys: StepCounter?
    }
    private var scrub: Scrub?

    init() {
        actions = ActionRunner(media: media, volume: volume, microphone: microphone, cleaning: cleaning)
        cleaning.changed = { [weak self] in self?.trackpad.isResting = $0 }
        trackpad.onSwipe = { [weak self] in self?.handle($0) }
        trackpad.onTap = { [weak self] in self?.handle($0) }
        trackpad.onDial = { [weak self] in self?.handle($0) }
        trackpad.canJump = { [weak self] in self?.level(for: $0) != nil }
    }

    func handle(_ event: SwipeEvent) {
        switch event {
        case .touched:
            pointer.remember()
        case .began(let edge):
            current = mapping[edge]
            // With fn the volume edge only changes the app in front.
            if current == .volume, Preferences.shared.holdKey != .fn, HoldKey.fn.isSatisfied { current = .appVolume }
            if current == .appVolume { appVolume.aim(at: NSWorkspace.shared.frontmostApplication) }
            Log.write("began \(edge.rawValue) \(current.rawValue)")
            pointer.lock()
            clicker.click()
            begin(edge)
        case .moved(let edge, let fraction, let time):
            pointer.putBack()
            move(edge, fraction, time)
        case .ended(let edge):
            pointer.unlock()
            if current != .off { onUse(.edge(edge)) }
            end(edge)
        }
    }
    private func begin(_ edge: Edge) {
        way = 0
        hasChangedTrack = false
        switch current {
        case .off, .changeTrack: break
        case .scrub: beginScrub(edge)
        case .arrowKeys: beginArrowKeys(edge)
        case .switchApps: beginSwitchingApps(edge)
        case .clipboard: beginPasting(edge)
        case .tabs, .zoom, .undo: beginSteps(edge)
        case .scroll: beginScrolling(edge)
        default: beginLevel(edge)
        }
    }
    private func move(_ edge: Edge, _ fraction: Double, _ time: Double) {
        switch current {
        case .off: break
        case .changeTrack: changeTrack(edge, fraction)
        case .scrub, .arrowKeys: continueScrub(fraction * factor, time)
        case .switchApps, .clipboard: continueSelection(edge, fraction)
        case .tabs, .zoom, .undo: continueSteps(edge, fraction * factor)
        case .scroll: continueScrolling(edge, fraction * factor)
        default: moveLevel(edge, fraction * factor)
        }
    }
    private func end(_ edge: Edge) {
        switch current {
        case .off: break
        case .changeTrack: overlay.hide(after: 0.7)
        case .scrub, .arrowKeys: endScrub()
        case .switchApps, .clipboard: endSelection()
        case .tabs, .zoom, .undo: overlay.hide(after: steps == nil ? 1.5 : 0.5)
        case .scroll: overlay.hide(after: 1.5)
        default: endLevel(edge)
        }
    }

    // MARK: Dial

    func handle(_ event: DialEvent) {
        // Scrolling has its place at the side, everything else shows up at the bottom.
        let edge: Edge = Preferences.shared.dial == .scroll ? .right : .bottom
        switch event {
        case .began:
            current = Preferences.shared.dial
            Log.write("dial \(current.rawValue)")
            pointer.remember()
            pointer.lock()
            catcher.place(for: 60)
            clicker.clickAtEnd()
            overlay.show(OverlayContent(edge: edge, symbol: "dial.medium", value: nil, title: current.name, detail: tr("circle with one finger", "mit einem Finger kreisen")))
            begin(edge)
        case .turned(let fraction, let time):
            pointer.putBack()
            // Clockwise is further down in the document.
            move(edge, current == .scroll ? -fraction : fraction, time)
        case .ended:
            catcher.remove()
            pointer.unlock()
            end(edge)
            if current == .scroll { overlay.hide(after: 0) }
        }
    }

    // MARK: Double taps

    func handle(_ message: TapRecognizer.Message) {
        switch message {
        case .touched: catcher.place()
        case .released: catcher.remove()
        case .doubleTapped(.edge(let edge)):
            catcher.remove(after: 0.5)
            jump(edge)
        case .doubleTapped(.corner(let corner)):
            catcher.remove(after: 0.5)  // the second click arrives shortly after lifting
            let action = mapping[corner]
            Log.write("corner \(corner.rawValue) \(action.stored.prefix { $0 != ":" })")
            clicker.click()
            onUse(.corner(corner))
            guard let (symbol, text) = actions.run(action) else { return }
            overlay.show(OverlayContent(edge: corner.isTop ? .top : .bottom, symbol: symbol, value: nil, title: text))
            overlay.hide(after: 1)
        }
    }

    /// To the fixed value, and with the next double tap back to where it was.
    private func jump(_ edge: Edge) {
        let control = mapping[edge], preset = Preferences.shared.edgeTap.value
        if control == .appVolume { appVolume.aim(at: NSWorkspace.shared.frontmostApplication) }
        guard let slider = level(for: control) else { return }
        clicker.click()
        guard let now = slider.read() else { showHint(edge, slider.hint); return overlay.hide(after: 1.5) }
        let isThere = abs(now - preset) < 0.02
        let target = isThere ? beforeJump[control] ?? now : preset
        if !isThere { beforeJump[control] = now }
        slider.set(target)
        current = control
        level = Level(value: target)
        showLevel(edge)
        level = nil
        overlay.hide(after: 1)
    }

    // MARK: Brightness, keyboard light, volume, microphone

    /// `nil` if this is no slider with a value we know.
    private func level(for control: Control) -> Adjustable? {
        switch control {
        case .volume, .microphone, .display, .keyboardLight, .alertVolume, .warmth, .appVolume:
            let slider = adjustable(for: control)
            return slider is StepAdjustable ? nil : slider
        default: return nil
        }
    }

    func adjustable(for control: Control) -> Adjustable {
        switch control {
        case .keyboardLight: return keyboard
        case .display: return display
        case .microphone: return microphone
        case .alertVolume: return alerts
        case .warmth: return warmth
        case .appVolume: return appVolume
        default: return volume
        }
    }
    private func beginLevel(_ edge: Edge) {
        if let a = adjustable(for: current) as? StepAdjustable {
            detent = Detent(value: 0, step: Preferences.shared.clickSpacing.fraction)
            if a.read() == nil { showHint(edge, a.hint) }
            return
        }
        guard let value = adjustable(for: current).read() else {
            level = nil
            return showHint(edge, adjustable(for: current).hint)
        }
        level = Level(value: value, minimum: current == .display ? Display.minimum : 0)
        applied = value
        detent = Detent(value: value, step: Preferences.shared.clickSpacing.fraction)
        showLevel(edge)
    }
    private func moveLevel(_ edge: Edge, _ fraction: Double) {
        if let a = adjustable(for: current) as? StepAdjustable {
            guard a.read() != nil else { return }
            way += fraction
            if detent.reached(way) { clicker.click() }
            return a.move(by: fraction)
        }
        guard level != nil else { return }
        let atEnd = level!.move(by: fraction)
        let value = level!.value
        let atDetent = detent.reached(value)
        if atEnd { clicker.clickAtEnd() } else if atDetent { clicker.click() }
        // Bundle the tiniest steps, but always hit the end exactly.
        if abs(value - applied) >= 0.004 || value == 1 || value == level!.minimum { apply(value) }
        showLevel(edge)
    }
    private func apply(_ value: Double) {
        guard value != applied else { return }
        applied = value
        adjustable(for: current).set(value)
    }
    private func endLevel(_ edge: Edge) {
        if let level {
            apply(level.value)
            Log.write("ended \(edge.rawValue) \(Int((level.value * 100).rounded()))")
        }
        let tooBright = current == .keyboardLight && (level?.value ?? 0) > 0 && keyboard.isSuppressed
        level = nil
        if tooBright { showHint(edge, tr("Too bright around you, macOS keeps the light off", "Umgebung zu hell, macOS lässt das Licht aus")) }
        overlay.hide(after: tooBright ? 2 : 0.7)
    }
    private func showLevel(_ edge: Edge) {
        guard let value = level?.value else { return }
        let symbol: String
        switch current {
        case .keyboardLight: symbol = value == 0 ? "light.min" : "light.max"
        case .display: symbol = value < 0.5 ? "sun.min" : "sun.max"
        case .warmth: symbol = value == 0 ? "moon" : "moon.fill"
        case .alertVolume: symbol = value == 0 ? "bell.slash" : "bell"
        case .microphone: symbol = value == 0 || microphone.isMuted == true ? "mic.slash" : "mic"
        default: symbol = value == 0 || volume.isMuted == true ? "speaker.slash" : value < 0.34 ? "speaker.wave.1" : value < 0.67 ? "speaker.wave.2" : "speaker.wave.3"
        }
        var content = OverlayContent(edge: edge, symbol: symbol, value: value)
        if current == .appVolume { content.icon = appVolume.app?.icon }
        overlay.show(content)
    }

    // MARK: Choosing

    private func beginSwitchingApps(_ edge: Edge) {
        let apps = recentApps.all
        guard apps.count > 1 else { return showHint(edge, tr("No other app is open", "Kein anderes Programm offen")) }
        selection = Selection(titles: apps.map { $0.localizedName ?? "" }, icons: apps.map { $0.icon ?? NSImage() }, choice: Choice(count: apps.count)) {
            RecentApps.activate(apps[$0])
        }
        showSelection(edge)
    }
    private func continueSelection(_ edge: Edge, _ fraction: Double) {
        guard selection?.choice.move(by: fraction * Preferences.shared.speed.factor) == true else { return }
        clicker.click()
        showSelection(edge)
    }
    /// The first entry is where it started, so nothing happens there.
    private func endSelection() {
        if let s = selection, s.choice.index > 0 { s.take(s.choice.index) }
        overlay.hide(after: selection == nil ? 1.5 : 0.3)
        selection = nil
    }
    private func showSelection(_ edge: Edge) {
        guard let s = selection else { return }
        let i = s.choice.index
        if s.icons.isEmpty {
            overlay.show(OverlayContent(edge: edge, symbol: i == 0 ? "xmark" : "doc.on.clipboard", value: nil, title: s.titles[i], detail: i == 0 ? nil : "\(i) / \(s.titles.count - 1)"))
        } else {
            overlay.show(OverlayContent(edge: edge, value: nil, title: s.titles[i], icons: s.icons, selected: i))
        }
    }
    /// It starts at "nothing", so touching the edge by accident pastes nothing.
    private func beginPasting(_ edge: Edge) {
        clipboard.look()
        let clips = clipboard.clips
        guard !clips.isEmpty else {
            return showHint(edge, clipboard.isAllowed ? tr("Nothing copied yet", "Noch nichts kopiert") : ClipboardHistory.hint)
        }
        selection = Selection(titles: [tr("Slide to choose", "Zum Auswählen wischen")] + clips.map(\.title), icons: [], choice: Choice(count: clips.count + 1)) { [weak self] i in
            guard let self else { return }
            clipboard.use(clips[i - 1])
            if Permissions.keys { return Keyboard.press("v", with: .maskCommand) }
            // Without the permission people press the keys themselves.
            DispatchQueue.main.async { self.overlay.show(OverlayContent(edge: edge, symbol: "doc.on.clipboard", value: nil, title: tr("Ready, paste with ⌘V", "Bereit, einfügen mit ⌘V"))); self.overlay.hide(after: 1.5) }
        }
        showSelection(edge)
    }

    // MARK: Tabs, zoom, undo

    private func beginSteps(_ edge: Edge) {
        steps = Permissions.keys ? current.stepsPerSwipe.map { StepCounter(stepsPerSwipe: $0) } : nil
        if steps == nil { showHint(edge, Permissions.keysMissing) }
    }
    private func continueSteps(_ edge: Edge, _ fraction: Double) {
        guard let new = steps?.move(by: fraction), new != 0 else { return }
        for _ in 0..<abs(new) { Keyboard.step(current, forward: new > 0) }
        clicker.click()
        let symbols: [Control: (String, String)] = [.tabs: ("arrow.right", "arrow.left"), .zoom: ("plus.magnifyingglass", "minus.magnifyingglass"), .undo: ("arrow.uturn.forward", "arrow.uturn.backward")]
        let isForward = new > 0
        overlay.show(OverlayContent(edge: edge, symbol: isForward ? symbols[current]!.0 : symbols[current]!.1, value: nil,
                                    title: current != .undo ? current.name : isForward ? tr("Redo", "Wiederholen") : tr("Undo", "Rückgängig")))
    }

    // MARK: Scrolling

    private func beginScrolling(_ edge: Edge) {
        scroller = Permissions.keys ? Scroller() : nil
        detent = Detent(value: 0)
        if scroller == nil { showHint(edge, Permissions.keysMissing) }
    }
    private func continueScrolling(_ edge: Edge, _ fraction: Double) {
        guard scroller != nil else { return }
        scroller!.move(by: fraction, isHorizontal: edge.isHorizontal)
        way += fraction
        if detent.reached(way) { clicker.click() }
    }

    // MARK: Changing tracks

    /// One swipe, one track. How far it goes on does not matter.
    private func changeTrack(_ edge: Edge, _ fraction: Double) {
        way += fraction
        guard !hasChangedTrack, abs(way) >= 0.15 else { return }
        hasChangedTrack = true
        guard let (symbol, text) = actions.run(way > 0 ? .nextTrack : .previousTrack) else { return }
        clicker.clickAtEnd()
        overlay.show(OverlayContent(edge: edge, symbol: symbol, value: nil, title: text))
    }

    // MARK: Scrubbing

    private func beginScrub(_ edge: Edge) {
        let s = Scrub(edge)
        scrub = s
        media.query { [weak self] answer in
            guard let self, scrub === s else { return }
            if answer?.usesArrowKeys == true { return beginArrowKeys(s) }
            guard let answer, answer.isPlaying == true else {
                return scrubFailed(s, answer == nil ? tr("No answer from macOS, please try again", "Keine Antwort von macOS, bitte noch einmal") : answer?.hint ?? Media.nothingPlaying)
            }
            guard let scrubber = Scrubber(position: answer.time ?? 0, duration: answer.duration ?? 0) else {
                return scrubFailed(s, tr("Cannot be scrubbed (e.g. a live stream)", "Lässt sich nicht spulen (z. B. Livesendung)"))
            }
            s.scrubber = scrubber
            s.start = scrubber.position
            s.title = answer.title
            for (fraction, time) in s.collected { s.scrubber!.move(by: fraction, time: time) }
            showScrub(s)
            if s.isOver { endScrub() }
        }
    }
    /// An edge that always scrubs with the arrow keys.
    private func beginArrowKeys(_ edge: Edge) {
        let s = Scrub(edge)
        scrub = s
        guard media.canPressArrowKeys else { return scrubFailed(s, media.arrowKeyHint) }
        beginArrowKeys(s)
    }
    private func beginArrowKeys(_ s: Scrub) {
        s.arrowKeys = StepCounter()
        for (fraction, _) in s.collected { pressArrowKeys(s, fraction) }
        if s.isOver { endScrub() }
    }
    private func pressArrowKeys(_ s: Scrub, _ fraction: Double) {
        let new = s.arrowKeys!.move(by: fraction)
        guard new != 0 else { return }
        for _ in 0..<abs(new) { media.pressArrowKey(forward: new > 0) }
        clicker.click()
        let count = s.arrowKeys!.count
        overlay.show(OverlayContent(edge: s.edge, symbol: count < 0 ? "backward" : "forward", value: nil,
                                    title: "\(abs(count)) × \(count < 0 ? tr("back", "zurück") : tr("forward", "vor"))"))
    }
    private func scrubFailed(_ s: Scrub, _ text: String) {
        s.hasFailed = true
        Log.write("scrub: \(text)")
        showHint(s.edge, text)
        if s.isOver { overlay.hide(after: 1.5) }
    }
    private func continueScrub(_ fraction: Double, _ time: Double) {
        guard let s = scrub, !s.hasFailed else { return }
        if s.arrowKeys != nil { return pressArrowKeys(s, fraction) }
        guard s.scrubber != nil else { return s.collected.append((fraction, time)) }
        let before = s.scrubber!.position
        let atEnd = s.scrubber!.move(by: fraction, time: time)
        if s.scrubber!.position != before { s.way += fraction }  // no more clicks past the end of the song
        let atDetent = s.detent.reached(s.way)
        if atEnd { clicker.clickAtEnd() } else if atDetent { clicker.click() }
        showScrub(s)
        // Listen along while swiping, but jump five times a second at most.
        let now = ProcessInfo.processInfo.systemUptime
        if now - s.lastSeek >= 0.2 {
            s.lastSeek = now
            media.seek(to: s.scrubber!.position)
        }
    }
    private func endScrub() {
        guard let s = scrub else { return }
        s.isOver = true
        if s.hasFailed { return overlay.hide(after: 1.5) }
        if s.arrowKeys != nil { return overlay.hide(after: 0.7) }
        guard let scrubber = s.scrubber else { return }  // the answer is still on its way and continues here
        media.seek(to: scrubber.position)
        Log.write("ended scrub \(timecode(s.start)) -> \(timecode(scrubber.position)) of \(timecode(scrubber.duration))")
        overlay.hide(after: 1.2)
        // Some apps accept the command and do nothing. That should not go unnoticed.
        guard abs(scrubber.position - s.start) > 8, scrubber.position < scrubber.duration - 5 else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self, scrub === s else { return }
            media.query { [weak self] after in
                guard let self, scrub === s, let time = after?.time, after?.title == s.title else { return }
                if abs(time - scrubber.position) > 6, abs(time - s.start) < 6 {
                    Log.write("scrub: the jump did not arrive")
                    showHint(s.edge, tr("This app does not allow scrubbing", "Dieses Programm lässt kein Spulen zu"))
                    overlay.hide(after: 2)
                }
            }
        }
    }
    private func showScrub(_ s: Scrub) {
        guard let scrubber = s.scrubber else { return }
        overlay.show(OverlayContent(edge: s.edge, symbol: "play", value: scrubber.position / scrubber.duration, title: s.title,
                                    leading: timecode(scrubber.position), trailing: timecode(scrubber.duration), isCard: true))
    }

    private func showHint(_ edge: Edge, _ text: String) {
        overlay.show(OverlayContent(edge: edge, symbol: "exclamationmark.circle", value: nil, title: text))
    }
}
