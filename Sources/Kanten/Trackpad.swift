import CoreGraphics
import Foundation
import KantenCore

/// Turns the fingers on the trackpad into swipes along the edge and taps in the corners.
///
/// Where the fingers come from is up to `FingerSource`.
final class Trackpad {
    /// Always arrives on the main thread.
    var onSwipe: ((SwipeEvent) -> Void)?
    var onTap: ((TapRecognizer.Message) -> Void)?
    var mapping = Mapping.standard { didSet { apply() } }
    /// Sliders that can jump to a fixed value on a double tap.
    var canJump: (Control) -> Bool = { _ in false }

    private let source = FingerSource()
    private let lock = NSLock()
    private var swipes = SwipeRecognizer(geometry: .init(width: 130, height: 80))
    private var taps = TapRecognizer(geometry: .init(width: 130, height: 80))
    private var lastFrame = 0.0
    private var watchdog: Timer?

    private(set) var geometry = SwipeRecognizer.Geometry(width: 130, height: 80)

    init() {
        source.onFingers = { [weak self] in self?.process($0, time: $1) }
        source.onSize = { [weak self] width, height in
            self?.geometry.width = width
            self?.geometry.height = height
            self?.apply()
        }
    }

    /// Returns `false` if no trackpad can be read.
    @discardableResult
    func start() -> Bool {
        stop()
        apply()
        return source.start()
    }
    func stop() {
        source.stop()
        cancel()
    }

    func apply() {
        let p = Preferences.shared
        geometry.edgeWidth = p.edgeWidth.mm
        lock.lock()
        swipes.geometry = geometry
        swipes.allowed = p.isOn ? mapping.activeEdges : []
        swipes.palms = p.palmGuard
        swipes.zone = p.startZone
        taps.palms = p.palmGuard
        taps.geometry = geometry
        taps.active = p.isOn ? Set(mapping.activeCorners.map(Spot.corner)) : []
        if p.isOn, p.edgeTap != .off { taps.active.formUnion(mapping.activeEdges.filter { canJump(mapping[$0]) }.map(Spot.edge)) }
        lock.unlock()
        if !p.isOn { cancel() }
    }

    /// The self-test feeds its fingers in here as well.
    func process(_ fingers: [Finger], time: Double) {
        lock.lock()
        let event = swipes.process(fingers, time: time, mayBegin: Trackpad.handsAreFree)
        let tap = taps.process(fingers, time: time, mayBegin: Trackpad.handsAreFree)
        lastFrame = ProcessInfo.processInfo.systemUptime
        lock.unlock()
        if let tap { DispatchQueue.main.async { [self] in onTap?(tap) } }
        guard let event else { return }
        DispatchQueue.main.async { [self] in
            switch event {
            case .began: watch()
            case .ended: watchdog?.invalidate()
            default: break
            }
            onSwipe?(event)
        }
    }

    /// Not while typing (palms), not with the mouse button down (something is being dragged),
    /// and if set, only while a key is held.
    private static func handsAreFree() -> Bool {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) > Preferences.shared.palmGuard.typingPause
            && !CGEventSource.buttonState(.combinedSessionState, button: .left)
            && Preferences.shared.holdKey.isSatisfied
    }

    /// If the data stops in the middle of a swipe (e.g. sleep), the pointer is released anyway.
    private func watch() {
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            lock.lock()
            let silence = ProcessInfo.processInfo.systemUptime - lastFrame
            lock.unlock()
            if silence > FingerSource.longestSilence { cancel() }
        }
    }

    private func cancel() {
        lock.lock()
        let event = swipes.cancel()
        lock.unlock()
        watchdog?.invalidate()
        if let event { onSwipe?(event) }
    }
}
