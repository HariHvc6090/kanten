import AppKit
import SwiftUI

/// Covers all screens for 30 seconds, so nothing is clicked or typed while somebody wipes the trackpad.
///
/// Needs no permission: the clicks and keys simply land in a window of Kanten.
final class CleaningMode {
    static let duration = 30
    private final class Shield: NSPanel {
        var ended: () -> Void = {}
        private var escape: Timer?
        override var canBecomeKey: Bool { true }
        override func keyDown(with e: NSEvent) {
            // Only held, because the key gets wiped too.
            guard e.keyCode == 53, !e.isARepeat else { return }
            escape = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in self?.ended() }
        }
        override func keyUp(with e: NSEvent) { if e.keyCode == 53 { escape?.invalidate() } }
        override func performKeyEquivalent(with e: NSEvent) -> Bool { true }
    }
    private final class Rest: ObservableObject { @Published var seconds = CleaningMode.duration }
    private struct Notice: View {
        @ObservedObject var rest: Rest
        @Environment(\.colorScheme) private var scheme
        var body: some View {
            VStack(spacing: 24) {
                Text("\(rest.seconds)").font(.system(size: 96, weight: .ultraLight, design: .monospaced)).monospacedDigit()
                Text(tr("Wipe away. Clicks and typing do nothing now.", "Jetzt wischen. Klicks und Tippen bewirken nichts.")).font(.system(size: 17, weight: .light, design: .monospaced))
                Text(tr("Hold esc to stop early", "esc gedrückt halten, um früher aufzuhören")).font(.system(size: 13, weight: .light, design: .monospaced)).opacity(0.6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).background(scheme == .dark ? Color(white: 0.09) : .white)
        }
    }

    /// Edges and corners rest meanwhile.
    var changed: (Bool) -> Void = { _ in }
    private(set) var isOn = false
    private var shields: [Shield] = []
    private var clock: Timer?
    private var before: NSRunningApplication?
    private let rest = Rest()

    func start() {
        guard !isOn else { return }
        isOn = true
        rest.seconds = Self.duration
        before = NSWorkspace.shared.frontmostApplication
        shields = NSScreen.screens.map { screen in
            let s = Shield(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            s.level = .screenSaver
            s.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            s.isReleasedWhenClosed = false
            s.hidesOnDeactivate = false
            s.contentView = NSHostingView(rootView: Notice(rest: rest))
            s.setFrame(screen.frame, display: true)
            s.ended = { [weak self] in self?.stop() }
            s.orderFrontRegardless()
            return s
        }
        NSApp.activate(ignoringOtherApps: true)
        shields.first?.makeKeyAndOrderFront(nil)
        // No ⌘Tab, no Dock and no menu bar as long as it lasts.
        NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableAppleMenu, .disableHideApplication]
        CGAssociateMouseAndMouseCursorPosition(0)
        changed(true)
        clock = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self else { return }
            rest.seconds -= 1
            if rest.seconds <= 0 { stop() }
        }
    }
    func stop() {
        guard isOn else { return }
        isOn = false
        clock?.invalidate()
        CGAssociateMouseAndMouseCursorPosition(1)
        NSApp.presentationOptions = []
        shields.forEach { $0.close() }
        shields = []
        if let before, before != .current { RecentApps.activate(before) }
        changed(false)
    }

    static func preview() -> some View { Notice(rest: Rest()) }
}
