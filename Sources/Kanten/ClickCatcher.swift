import AppKit

/// Catches the click that macOS fires on a tap ("Tap to click").
///
/// A small invisible window sits under the pointer for a moment, so a tap in the corner does not also
/// click something in the app below. Other apps solve this with the Accessibility permission, this way needs none.
final class ClickCatcher {
    private final class Surface: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {}
        override func mouseUp(with event: NSEvent) {}
        override func rightMouseDown(with event: NSEvent) {}
        override func rightMouseUp(with event: NSEvent) {}
    }
    private let window: NSPanel
    private var removal: DispatchWorkItem?

    init() {
        window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 24, height: 24), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.isOpaque = false
        // Fully transparent, macOS would let the clicks through.
        window.backgroundColor = NSColor(white: 0.5, alpha: 0.01)
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = false
        window.contentView = Surface()
    }

    func place(for seconds: Double = 0.7) {
        let m = NSEvent.mouseLocation
        window.setFrameOrigin(NSPoint(x: m.x - 12, y: m.y - 12))
        window.orderFrontRegardless()
        remove(after: seconds)
    }
    func remove(after seconds: Double = 0) {
        removal?.cancel()
        guard seconds > 0 else { return window.orderOut(nil) }
        let work = DispatchWorkItem { [weak self] in self?.window.orderOut(nil) }
        removal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}
