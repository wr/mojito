import AppKit

/// Carries the last screen's pulse past the window, so the whole display glows
/// for a moment. It never takes clicks, and it fades away by itself.
@MainActor
final class ScreenGlow {
    /// The glow goes around this window, not over it.
    weak var window: NSWindow?

    private var panel: NSPanel?
    private var ending: Task<Void, Never>?
    private var deactivation: NSObjectProtocol?

    /// Over the menu bar and the Dock, under the icon's flight to the menu bar.
    private static let level = NSWindow.Level(NSWindow.Level.popUpMenu.rawValue - 1)
    private static let hold: TimeInterval = 0.1
    private static let fade: TimeInterval = 0.8

    /// Lime at the icon to teal at the rim, like the window's own glow.
    private static func tone(dark: Bool) -> (core: NSColor, middle: NSColor, rim: NSColor, ripple: NSColor) {
        func rgb(_ hex: UInt32, _ alpha: CGFloat) -> NSColor {
            NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
        }
        return dark
            ? (rgb(0x7FDC6A, 0.70), rgb(0x33B073, 0.50), rgb(0x168A74, 0.38), rgb(0xB6F09A, 0.9))
            : (rgb(0xE6FBC0, 0.92), rgb(0xB2EBA6, 0.74), rgb(0x7FD9B2, 0.58), rgb(0xF3FFDF, 1))
    }

    /// How far a pulse has to go to fill the display it starts on.
    static func reach(from origin: CGPoint) -> CGFloat? {
        guard let frame = screen(at: origin)?.frame else { return nil }
        let farthest = hypot(max(origin.x - frame.minX, frame.maxX - origin.x),
                             max(origin.y - frame.minY, frame.maxY - origin.y))
        return farthest / (1 - RippleView.front(at: 1))
    }

    func pulse(from origin: CGPoint) {
        // Never over another app the user has moved on to.
        guard NSApp.isActive, let window, let screen = Self.screen(at: origin), let reach = Self.reach(from: origin) else { return }
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let tone = Self.tone(dark: window.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
        let center = CGPoint(x: origin.x - screen.frame.minX, y: screen.frame.maxY - origin.y)

        if panel?.frame != screen.frame { dismiss() }
        let view: RippleView
        if let panel, let current = panel.contentView as? RippleView {
            view = current
            panel.animator().alphaValue = 1
        } else {
            view = RippleView(frame: CGRect(origin: .zero, size: screen.frame.size))
            let glow = RippleView.disc([tone.core, tone.middle, tone.rim, tone.rim.withAlphaComponent(0)], center: center, reach: reach) {
                [0.16, 0.36, max(1 - RippleView.front(at: $0) / $0, 0.36), 1]
            }
            view.layer?.addSublayer(glow)
            show(view, on: screen, under: window)
            if still {
                let appear = CABasicAnimation(keyPath: "opacity")
                appear.fromValue = 0
                appear.duration = 0.8
                glow.add(appear, forKey: "appear")
            } else {
                RippleView.spread(glow)
            }
        }
        if !still {
            view.stayAwake(color: tone.rim)
            view.pulse(from: center, reach: reach, color: tone.ripple)
        }

        ending?.cancel()
        ending = Task { [weak self] in
            try? await Task.sleep(for: .seconds((still ? 0.8 : RippleView.duration) + Self.hold))
            guard !Task.isCancelled else { return }
            self?.fadeOut(Self.fade)
            try? await Task.sleep(for: .seconds(Self.fade))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    func dismiss() {
        ending?.cancel()
        ending = nil
        if let deactivation { NotificationCenter.default.removeObserver(deactivation) }
        deactivation = nil
        guard let panel else { return }
        window?.level = .normal
        fadeOut(0.25) { MainActor.assumeIsolated { panel.orderOut(nil) } }
        self.panel = nil
    }

    private func show(_ view: RippleView, on screen: NSScreen, under window: NSWindow) {
        let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = Self.level
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.transient, .ignoresCycle]
        panel.contentView = view
        window.level = Self.level
        panel.order(.below, relativeTo: window.windowNumber)
        self.panel = panel

        // The window only floats while the app is in front.
        deactivation = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.dismiss() } }
    }

    private func fadeOut(_ duration: TimeInterval, then finish: (@Sendable () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel?.animator().alphaValue = 0
        }, completionHandler: finish)
    }

    private static func screen(at point: CGPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) }
    }
}
