import AppKit
import KantenCore
import SwiftUI

/// What the overlay shows right now.
struct OverlayContent: Equatable {
    var edge: Edge = .right
    var symbol = "sun.max"
    /// 0 to 1. `nil` means there is only a message.
    var value: Double? = 0
    var title: String?
    var leading = ""
    var trailing = ""
    /// Wide card with title and time, no matter on which edge.
    var isCard = false
    /// Small print behind a message.
    var detail: String?
    /// Instead of the symbol, to show which app is meant.
    var icon: NSImage?
    /// A row of icons to choose from.
    var icons: [NSImage] = []
    var selected = 0
}

/// Small overlay at the screen edge that matches the trackpad edge.
/// White, hairline, light monospaced type, inverted in dark mode.
struct OverlayView: View {
    var content: OverlayContent
    @Environment(\.colorScheme) private var scheme

    private var paper: Color { scheme == .dark ? Color(white: 0.09) : .white }
    private var ink: Color { scheme == .dark ? .white : .black }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 16, style: .continuous) }

    var body: some View {
        Group {
            if !content.icons.isEmpty {
                VStack(spacing: 8) { iconRow; Text(content.title ?? "").font(type(13)).lineLimit(1) }
                    .padding(16).frame(minWidth: 200)
            } else if content.value == nil {
                HStack(spacing: 8) {
                    symbol
                    Text(content.title ?? "").font(type(13)).lineLimit(1).truncationMode(.tail).frame(maxWidth: 420).fixedSize()
                    if let detail = content.detail { Text(detail).font(type(11)).lineLimit(1).fixedSize().opacity(0.6).padding(.leading, 8) }
                }
                    .padding(.horizontal, 16).frame(height: 48)
            } else if content.isCard {
                VStack(alignment: .leading, spacing: 8) {
                    if let title = content.title { Text(title).font(type(12)).lineLimit(1).truncationMode(.tail) }
                    bar(horizontal: true)
                    HStack {
                        Text(content.leading).font(type(17))
                        Spacer()
                        Text(content.trailing).font(type(12)).opacity(0.6)
                    }
                }
                .padding(16).frame(width: 400)
            } else if content.edge.isHorizontal {
                HStack(spacing: 16) { symbol; bar(horizontal: true); number.frame(width: 40, alignment: .trailing) }
                    .padding(.horizontal, 16).frame(width: 300, height: 48)
            } else {
                VStack(spacing: 16) { number; bar(horizontal: false); symbol }
                    .padding(.vertical, 16).frame(width: 56, height: 240)
            }
        }
        .foregroundStyle(ink)
        .background(paper, in: shape)
        .overlay(shape.strokeBorder(ink.opacity(0.18), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.14), radius: 12, y: 4)
        .padding(24)
    }

    private func type(_ size: CGFloat) -> Font { .system(size: size, weight: .light, design: .monospaced) }
    /// Nine at most, the selected one in the middle if possible.
    private var iconRow: some View {
        let shown = 9, first = max(0, min(content.selected - shown / 2, content.icons.count - shown))
        return HStack(spacing: 4) {
            ForEach(Array(content.icons.enumerated().dropFirst(first).prefix(shown)), id: \.offset) { i, icon in
                Image(nsImage: icon).resizable().frame(width: 36, height: 36).padding(6)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(ink.opacity(i == content.selected ? 0.9 : 0), lineWidth: 1))
                    .opacity(i == content.selected ? 1 : 0.55)
            }
        }
    }
    @ViewBuilder private var symbol: some View {
        if let icon = content.icon { Image(nsImage: icon).resizable().frame(width: 24, height: 24) } else { plainSymbol }
    }
    private var plainSymbol: some View {
        Image(systemName: content.symbol).font(.system(size: 16, weight: .light)).frame(width: 24, height: 20)
    }
    private var number: some View {
        Text("\(Int(((content.value ?? 0) * 100).rounded()))").font(type(17)).monospacedDigit()
    }
    private func bar(horizontal: Bool) -> some View {
        GeometryReader { g in
            let length = horizontal ? g.size.width : g.size.height
            let filled = max(0, min(1, content.value ?? 0)) * length
            ZStack(alignment: horizontal ? .leading : .bottom) {
                Capsule().fill(ink.opacity(0.15))
                Capsule().fill(ink).frame(width: horizontal ? filled : nil, height: horizontal ? nil : filled)
            }
        }
        .frame(width: horizontal ? nil : 3, height: horizontal ? 3 : nil)
    }
}

/// The window for it: floats above everything, takes neither clicks nor focus.
final class Overlay {
    private let window: NSPanel
    private let view = NSHostingView(rootView: OverlayView(content: OverlayContent()))
    private var hiding: DispatchWorkItem?
    private var restingPlace = NSPoint.zero

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.alphaValue = 0
    }

    func show(_ content: OverlayContent) {
        hiding?.cancel()
        hiding = nil
        view.rootView = OverlayView(content: content)
        let size = view.fittingSize
        let mouse = NSEvent.mouseLocation
        guard let area = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame else { return }
        var place = NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2)
        var offset = NSPoint.zero
        switch content.edge {
        case .bottom: place.y = area.minY; offset.y = -8
        case .top: place.y = area.maxY - size.height; offset.y = 8
        case .left: place.x = area.minX; offset.x = -8
        case .right: place.x = area.maxX - size.width; offset.x = 8
        }
        let isNew = !window.isVisible || restingPlace != place
        let hasNewSize = window.isVisible && window.frame.size != size
        restingPlace = place
        if isNew {
            // Slides in from the matching edge, with "Reduce motion" it only fades in.
            if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { offset = .zero }
            window.setFrame(NSRect(origin: NSPoint(x: place.x + offset.x, y: place.y + offset.y), size: size), display: true)
            window.orderFrontRegardless()
        }
        if isNew || hasNewSize || window.alphaValue < 1 {
            fade(to: 1, frame: NSRect(origin: place, size: size))
        }
    }

    func hide(after seconds: Double) {
        hiding?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            fade(to: 0, frame: window.frame) { [weak self] in
                if let self, window.alphaValue == 0 { window.orderOut(nil) }
            }
        }
        hiding = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func fade(to alpha: CGFloat, frame: NSRect, then: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ c in
            c.duration = 0.2
            c.timingFunction = CAMediaTimingFunction(controlPoints: 0, 0, 0.5, 1)
            window.animator().alphaValue = alpha
            window.animator().setFrame(frame, display: true)
        }, completionHandler: then)
    }
}
