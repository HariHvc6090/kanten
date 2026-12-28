import CoreGraphics
import Foundation
import KantenCore

/// Artificial fingers for the tests.
@MainActor
enum FakeFingers {
    /// While somebody types or clicks the edges do not count: wait a moment.
    static func waitForQuiet() async {
        while CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 0.8
            || CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown) < 0.8
            || CGEventSource.buttonState(.combinedSessionState, button: .left) {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }
    static func swipe(_ c: Controller, _ edge: Edge, _ way: Double, duration: Double = 340) async {
        await waitForQuiet()
        for i in 0...30 {
            let along = 0.5 - way / 2 + way * Double(i) / 30
            let f: Finger
            switch edge {
            case .bottom: f = Finger(id: 1, x: along, y: 0.02)
            case .top: f = Finger(id: 1, x: along, y: 0.98)
            case .left: f = Finger(id: 1, x: 0.01, y: along)
            case .right: f = Finger(id: 1, x: 0.99, y: along)
            }
            c.trackpad.process([f], time: Double(i) * duration / 31_000)
            try? await Task.sleep(for: .microseconds(Int(duration * 1000 / 31)))
        }
        c.trackpad.process([], time: 1)
        try? await Task.sleep(for: .milliseconds(350))
    }
    /// Diagonally out of the bottom left corner, then in circles. Clockwise is positive.
    static func dial(_ c: Controller, turns: Double) async {
        await waitForQuiet()
        func show(_ f: Finger?) async { c.trackpad.process(f.map { [$0] } ?? [], time: ProcessInfo.processInfo.systemUptime); try? await Task.sleep(for: .milliseconds(8)) }
        for i in 0...16 { await show(Finger(id: 1, x: 0.02 + Double(i) / 100, y: 0.03 + Double(i) * 1.6 / 100)) }
        await show(nil)
        let steps = Int(abs(turns) * 70)
        for i in 0...steps {
            let angle = -Double(i) / Double(steps) * turns * 2 * .pi
            await show(Finger(id: 2, x: 0.5 + 0.11 * cos(angle), y: 0.5 + 0.18 * sin(angle)))
        }
        await show(nil)
    }
    static func doubleTap(_ c: Controller, _ corner: Corner) async {
        await doubleTap(c, Finger(id: 1, x: corner.isLeft ? 0.03 : 0.97, y: corner.isTop ? 0.95 : 0.05))
    }
    static func doubleTap(_ c: Controller, _ f: Finger) async {
        await waitForQuiet()
        for i in 0..<2 {
            c.trackpad.process([f], time: Double(i) * 0.2)
            c.trackpad.process([], time: Double(i) * 0.2 + 0.08)
        }
        try? await Task.sleep(for: .milliseconds(300))
    }
}
