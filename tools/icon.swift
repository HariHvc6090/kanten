import AppKit
// Draws the app icon: a white trackpad with a hairline and one bold edge.
let folder = CommandLine.arguments[1]
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = CGFloat(points * scale)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(px), pixelsHigh: Int(px), bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let u = px / 1024
    NSColor.white.setFill()
    NSBezierPath(roundedRect: NSRect(x: 100 * u, y: 100 * u, width: 824 * u, height: 824 * u), xRadius: 185 * u, yRadius: 185 * u).fill()
    let pad = NSRect(x: 232 * u, y: 322 * u, width: 560 * u, height: 380 * u)
    let frame = NSBezierPath(roundedRect: pad, xRadius: 60 * u, yRadius: 60 * u)
    frame.lineWidth = max(1, 14 * u)
    NSColor(white: 0.55, alpha: 1).setStroke()
    frame.stroke()
    let line = NSBezierPath()
    line.move(to: NSPoint(x: 340 * u, y: 392 * u)); line.line(to: NSPoint(x: 684 * u, y: 392 * u))
    line.lineWidth = max(2, 52 * u); line.lineCapStyle = .round
    NSColor.black.setStroke()
    line.stroke()
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder + "/" + name))
}
