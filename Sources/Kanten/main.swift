import AppKit

let arguments = CommandLine.arguments
let app = NSApplication.shared
app.setActivationPolicy(.accessory)

func run() {
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
}

if arguments.contains("--selftest") {
    Task { @MainActor in exit(await SelfTest.run() ? 0 : 1) }
    app.run()
} else if arguments.contains("--testwindow") {
    MainActor.assumeIsolated { SelfTest.showTestWindow() }
} else if let i = arguments.firstIndex(of: "--snapshots"), arguments.count > i + 1 {
    MainActor.assumeIsolated { Snapshots.save(to: arguments[i + 1]) }
} else {
    run()
}
