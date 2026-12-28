import AppKit

/// The open apps, the one used last comes first.
final class RecentApps {
    private var order: [pid_t] = []
    private var observer: NSObjectProtocol?

    init() {
        let workspace = NSWorkspace.shared
        if let front = workspace.frontmostApplication { order = [front.processIdentifier] }
        observer = workspace.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            order.removeAll { $0 == app.processIdentifier }
            order.insert(app.processIdentifier, at: 0)
        }
    }
    deinit { if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) } }

    /// Only what is in the Dock.
    var all: [NSRunningApplication] {
        let open = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
        let known = order.compactMap { pid in open.first { $0.processIdentifier == pid } }
        return known + open.filter { !order.contains($0.processIdentifier) }
    }
    static func activate(_ app: NSRunningApplication) {
        guard let url = app.bundleURL else { _ = app.activate(); return }
        // macOS ignores a plain activate() from an app that is in the background itself.
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}
