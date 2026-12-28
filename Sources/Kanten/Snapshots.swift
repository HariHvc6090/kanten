import AppKit
import KantenCore
import SwiftUI

/// `Kanten --snapshots <folder>`: saves all overlays and windows in light and dark. Add `-language de` for German.
@MainActor
enum Snapshots {
    static func save(to folder: String) {
        let all: [(String, OverlayContent)] = [
            ("right", OverlayContent(edge: .right, symbol: "sun.max", value: 0.72)),
            ("top", OverlayContent(edge: .top, symbol: "speaker.wave.3", value: 1)),
            ("bottom", OverlayContent(edge: .bottom, symbol: "play", value: 0.42,
                                      title: tr("A rather long title that no longer fits into the line", "Ein ziemlich langer Titel, der nicht mehr in die Zeile passt"),
                                      leading: "1:02:05", trailing: "2:27:40", isCard: true)),
            ("corner", OverlayContent(edge: .top, symbol: "mic.slash", value: nil, title: tr("Microphone off", "Mikrofon aus"))),
            ("apps", OverlayContent(edge: .bottom, value: nil, title: "Safari", icons: ["Mail", "Safari", "Music", "Calendar", "Notes"].map {
                NSWorkspace.shared.icon(forFile: ["/System/Applications/\($0).app", "/Applications/\($0).app"].first(where: FileManager.default.fileExists) ?? "/")
            }, selected: 1)),
            ("clipboard", OverlayContent(edge: .bottom, symbol: "doc.on.clipboard", value: nil, title: tr("Meet at 7 at the station", "Treffen um 7 am Bahnhof"), detail: "2 / 9")),
        ]
        let row = { (scheme: ColorScheme) in
            HStack(spacing: 0) { ForEach(all, id: \.0) { OverlayView(content: $0.1) } }
                .background(scheme == .dark ? Color(white: 0.2) : Color(white: 0.85)).environment(\.colorScheme, scheme)
        }
        let r = ImageRenderer(content: VStack(spacing: 0) { row(.light); row(.dark) })
        r.scale = 2
        // App icons can be HDR, a picture for a website should not be.
        if let image = r.cgImage, let plain = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            plain.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            if let done = plain.makeImage() { write(NSBitmapImageRep(cgImage: done), folder + "/overlays.png") }
        }

        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            write(SettingsView(model: SettingsModel()), appearance, folder + "/settings-\(name).png")
            for isInstalled in [false, true] {
                let m = IntroductionModel(settings: SettingsModel(), isInstalled: isInstalled)
                while m.canGoBack { m.back() }
                for _ in m.pages {
                    write(IntroductionView(model: m), appearance, folder + "/introduction-\(m.page)-\(name).png")
                    if m.page == .tryOut {
                        m.didUse(.edge(.top))
                        write(IntroductionView(model: m), appearance, folder + "/introduction-tryOut-success-\(name).png")
                    }
                    m.next()
                }
            }
            write(CleaningMode.preview().frame(width: 720, height: 450), appearance, folder + "/cleaning-\(name).png")
        }
    }
    private static func write(_ view: some View, _ appearance: NSAppearance.Name, _ path: String) {
        let v = NSHostingView(rootView: view)
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: v.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        w.appearance = NSAppearance(named: appearance)
        w.contentView = v
        v.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date() + 0.3)
        // Twice the resolution, no matter which screen is connected.
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * 2), pixelsHigh: Int(v.bounds.height * 2), bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        rep.size = v.bounds.size
        v.cacheDisplay(in: v.bounds, to: rep)
        write(rep, path)
    }
    private static func write(_ rep: NSBitmapImageRep, _ path: String) {
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
