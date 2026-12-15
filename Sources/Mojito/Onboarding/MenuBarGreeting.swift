import AppKit
import SwiftUI

/// Shows where the app lives: the app icon flies from the window up to the
/// real menu-bar icon, and a note appears under it.
@MainActor
final class MenuBarGreeting {
    /// The icon's frame on screen, or nil when it isn't on show.
    private let icon: () -> CGRect?
    private var flight: NSPanel?
    private var note: NSPanel?
    private var pending: Task<Void, Never>?

    init(icon: @escaping () -> CGRect?) {
        self.icon = icon
    }

    /// - Parameter origin: the icon it leaves from, in screen coordinates.
    func play(from origin: CGRect?) {
        dismiss()
        guard let target = icon() else { return }
        pending = Task { [weak self] in
            if let origin, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                guard let duration = self?.fly(from: origin, to: target) else { return }
                try? await Task.sleep(for: .seconds(duration))
            }
            guard !Task.isCancelled, let self else { return }
            self.flight?.orderOut(nil)
            self.flight = nil
            self.showNote(under: self.icon() ?? target)
        }
    }

    func dismiss() {
        pending?.cancel()
        pending = nil
        flight?.orderOut(nil)
        flight = nil
        guard let note else { return }
        self.note = nil
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            note.animator().alphaValue = 0
        } completionHandler: {
            note.orderOut(nil)
        }
    }

    // MARK: - Flight

    /// Returns how long it takes, or zero if the two are on different screens,
    /// which no one window can cross.
    private func fly(from origin: CGRect, to target: CGRect) -> TimeInterval {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: target.midX, y: target.midY - 1)) }),
              screen.frame.contains(CGPoint(x: origin.midX, y: origin.midY)),
              let picture = Self.icon(scale: screen.backingScaleFactor)
        else { return 0 }

        let panel = Self.overlay(screen.frame)
        let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        view.wantsLayer = true
        panel.contentView = view

        let layer = CALayer()
        layer.contents = picture
        layer.bounds = CGRect(x: 0, y: 0, width: Self.side, height: Self.side)
        let start = CGPoint(x: origin.midX - screen.frame.minX, y: origin.midY - screen.frame.minY)
        let end = CGPoint(x: target.midX - screen.frame.minX, y: target.midY - screen.frame.minY)
        layer.position = end
        view.layer?.addSublayer(layer)

        // Straight up out of the window first, then over to the icon.
        let path = CGMutablePath()
        path.move(to: start)
        path.addCurve(
            to: end,
            control1: CGPoint(x: start.x - (end.x - start.x) * 0.06, y: start.y + (end.y - start.y) * 0.62),
            control2: CGPoint(x: end.x - (end.x - start.x) * 0.10, y: end.y - (end.y - start.y) * 0.16)
        )
        let move = CAKeyframeAnimation(keyPath: "position")
        move.path = path
        move.timingFunction = CAMediaTimingFunction(controlPoints: 0.5, 0.05, 0.3, 1)
        let size = CAKeyframeAnimation(keyPath: "transform.scale")
        size.values = [0.5, 1.0, 0.9, 0.34]
        size.keyTimes = [0, 0.25, 0.7, 1]
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 1, 1, 0]
        fade.keyTimes = [0, 0.10, 0.94, 1]
        let group = CAAnimationGroup()
        group.animations = [move, size, fade]
        group.duration = 1.35
        group.fillMode = .forwards
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: "flight")

        panel.orderFrontRegardless()
        flight = panel
        return group.duration
    }

    private static let side: CGFloat = 76

    private static func icon(scale: CGFloat) -> CGImage? {
        guard let icon = AppInfo.appIcon else { return nil }
        let renderer = ImageRenderer(content: Image(nsImage: icon)
            .resizable()
            .frame(width: side - 20, height: side - 20)
            .shadow(color: .black.opacity(0.3), radius: 5, y: 3)
            .padding(10))
        renderer.scale = scale
        return renderer.cgImage
    }

    // MARK: - Note

    private func showNote(under icon: CGRect) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: icon.midX, y: icon.midY - 1)) })
        else { return }
        let measuring = NSHostingView(rootView: MenuBarNote(arrow: 0) {})
        let size = measuring.fittingSize
        let margin: CGFloat = 8
        let x = min(max(icon.midX - size.width / 2, screen.frame.minX + margin), screen.frame.maxX - margin - size.width)
        let frame = CGRect(x: x, y: icon.minY - size.height - 1, width: size.width, height: size.height)

        let panel = Self.overlay(frame)
        panel.ignoresMouseEvents = false
        panel.contentView = NSHostingView(rootView: MenuBarNote(arrow: icon.midX - x) { [weak self] in self?.dismiss() })
        panel.alphaValue = 0
        panel.setFrameOrigin(CGPoint(x: frame.minX, y: frame.minY - 8))
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrameOrigin(frame.origin)
        }
        note = panel
    }

    private static func overlay(_ frame: CGRect) -> NSPanel {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        return panel
    }
}

/// A small speech bubble whose point touches the menu-bar icon.
private struct MenuBarNote: View {
    /// Where the point is, from the left edge.
    let arrow: CGFloat
    let close: () -> Void

    var body: some View {
        Button(action: close) {
            Text("\(AppInfo.displayName) lives up here")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .padding(.horizontal, 16)
                .padding(.top, 9 + Shape.arrowHeight)
                .padding(.bottom, 9)
                .background { bubble }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .padding([.horizontal, .bottom], Self.margin)
    }

    @ViewBuilder
    private var bubble: some View {
        let shape = Shape(arrow: arrow - Self.margin)
        if #available(macOS 26.0, *) {
            // macOS ignores a glass tint in a panel that's never key, so the
            // colour goes on top.
            Color.clear.glassEffect(.regular, in: shape)
                .overlay { shape.fill(Color(nsColor: .windowBackgroundColor).opacity(0.5)) }
        } else {
            shape.fill(.regularMaterial)
                .overlay { shape.stroke(Color.primary.opacity(0.12), lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.22), radius: 8, y: 4)
        }
    }

    /// Room for the shadow.
    private static let margin: CGFloat = 16

    struct Shape: SwiftUI.Shape {
        static let arrowHeight: CGFloat = 7
        let arrow: CGFloat

        func path(in rect: CGRect) -> Path {
            let body = CGRect(x: rect.minX, y: rect.minY + Self.arrowHeight, width: rect.width, height: rect.height - Self.arrowHeight)
            let tip = min(max(arrow, body.height / 2 + 7), rect.width - body.height / 2 - 7)
            var point = Path()
            point.move(to: CGPoint(x: tip - 7, y: body.minY + 0.5))
            point.addQuadCurve(to: CGPoint(x: tip, y: rect.minY), control: CGPoint(x: tip - 2, y: body.minY))
            point.addQuadCurve(to: CGPoint(x: tip + 7, y: body.minY + 0.5), control: CGPoint(x: tip + 2, y: body.minY))
            point.closeSubpath()
            // One outline, so the glass has no edge between the two.
            return Path(roundedRect: body, cornerRadius: body.height / 2, style: .continuous).union(point)
        }
    }
}
