import AppKit

/// Puts the front window on one half of the screen or all of it, and back. Needs the permission "Accessibility".
final class WindowTiler {
    enum Place { case left, right, full }
    enum Answer { case done, back, noWindow, refused }
    private struct Entry { let window: AXUIElement; let original: CGRect; let place: Place }
    private var moved: [Entry] = []

    func put(_ place: Place, in app: NSRunningApplication? = NSWorkspace.shared.frontmostApplication) -> Answer {
        guard let app, let window = WindowTiler.window(of: app), let now = WindowTiler.frame(of: window) else { return .noWindow }
        let known = moved.firstIndex { CFEqual($0.window, window) }
        guard let target = WindowTiler.target(place, for: now) else { return .noWindow }
        // The same corner again puts it back, unless somebody has moved the window in the meantime.
        if let known, moved[known].place == place, WindowTiler.isClose(now, target) {
            let original = moved.remove(at: known).original
            WindowTiler.set(window, original)
            return .back
        }
        let original = known.map { moved.remove(at: $0).original } ?? now
        WindowTiler.set(window, target)
        guard let after = WindowTiler.frame(of: window), WindowTiler.isClose(CGRect(origin: after.origin, size: target.size), target) else { return .refused }
        moved = moved.suffix(20) + [Entry(window: window, original: original, place: place)]
        return .done
    }

    /// Some apps only allow certain sizes, so do not take it too exactly.
    private static func isClose(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 20 && abs(a.minY - b.minY) < 20 && abs(a.width - b.width) < 60 && abs(a.height - b.height) < 60
    }
    /// Accessibility counts from the top left corner of the main screen, AppKit from the bottom left.
    private static func target(_ place: Place, for window: CGRect) -> CGRect? {
        guard let main = NSScreen.screens.first else { return nil }
        let areas = NSScreen.screens.map { s in
            CGRect(x: s.visibleFrame.minX, y: main.frame.maxY - s.visibleFrame.maxY, width: s.visibleFrame.width, height: s.visibleFrame.height)
        }
        func shared(_ r: CGRect) -> CGFloat { let i = r.intersection(window); return i.isNull ? 0 : i.width * i.height }
        guard let area = areas.max(by: { shared($0) < shared($1) }) else { return nil }
        let half = (area.width / 2).rounded(.down)
        switch place {
        case .left: return CGRect(x: area.minX, y: area.minY, width: half, height: area.height)
        case .right: return CGRect(x: area.maxX - half, y: area.minY, width: half, height: area.height)
        case .full: return area
        }
    }
    static func window(of app: NSRunningApplication) -> AXUIElement? {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.5)  // an app that hangs must not take Kanten with it
        var window: AnyObject?
        for name in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] where AXUIElementCopyAttributeValue(element, name as CFString, &window) == .success {
            guard let window, CFGetTypeID(window) == AXUIElementGetTypeID() else { continue }
            let found = window as! AXUIElement
            AXUIElementSetMessagingTimeout(found, 0.5)
            return found
        }
        return nil
    }
    static func frame(of window: AXUIElement) -> CGRect? {
        var position: AnyObject?, size: AnyObject?, r = CGRect.zero
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success, let position, let size,
              AXValueGetValue(position as! AXValue, .cgPoint, &r.origin), AXValueGetValue(size as! AXValue, .cgSize, &r.size) else { return nil }
        return r
    }
    private static func set(_ window: AXUIElement, _ r: CGRect) {
        var origin = r.origin, size = r.size
        guard let position = AXValueCreate(.cgPoint, &origin), let extent = AXValueCreate(.cgSize, &size) else { return }
        // Size twice: at the old place there may not have been enough room for the new size.
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
    }
}
