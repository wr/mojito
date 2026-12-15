import AppKit
import SwiftUI

/// Rings of light that spread from a point. Core Animation draws them, so they
/// stay smooth across a whole display and match inside and outside the window.
final class RippleView: NSView {
    static let duration: TimeInterval = 3.4
    private static let rings = 3
    private static let stagger: TimeInterval = 0.3
    /// The same curve in both animation systems.
    static let pace = CAMediaTimingFunction(controlPoints: 0.3, 0.35, 0.45, 1)
    static let travel = Animation.timingCurve(0.3, 0.35, 0.45, 1, duration: duration)
    /// How much of the glow behind the rings is solid; the rest is its soft edge.
    static let solid: CGFloat = 0.72

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func pulse(from center: CGPoint, reach: CGFloat, color: NSColor) {
        let clear = color.withAlphaComponent(0)
        for order in 0..<Self.rings {
            let ring = Self.disc([(clear, 0.8), (color, 0.96), (clear, 1)], center: center, reach: reach)
            ring.opacity = 0
            layer?.addSublayer(ring)

            let strength = 0.75 - 0.2 * Double(order)
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, strength, 0]
            fade.keyTimes = [0, 0.08, 1]
            CATransaction.begin()
            CATransaction.setCompletionBlock { ring.removeFromSuperlayer() }
            Self.spread(ring, with: [fade], delay: Self.stagger * Double(order))
            CATransaction.commit()
        }
    }

    /// Call with each pulse that starts behind another window. macOS stops
    /// drawing animations that are wholly covered by a solid window and only
    /// looks again once a second, so the rings would come out late. A layer too
    /// faint to see, animating across the whole view, keeps them going.
    func stayAwake(color: NSColor) {
        let veil = CALayer()
        veil.frame = bounds
        veil.backgroundColor = color.withAlphaComponent(0.004).cgColor
        layer?.addSublayer(veil)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.5
        fade.duration = Self.duration + Self.stagger * Double(Self.rings - 1)
        CATransaction.begin()
        CATransaction.setCompletionBlock { veil.removeFromSuperlayer() }
        veil.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    /// A circle `reach` in radius, coloured from its centre to its edge.
    static func disc(_ stops: [(color: NSColor, at: CGFloat)], center: CGPoint, reach: CGFloat) -> CAGradientLayer {
        // Core Animation lets a little of the colour before the last stop leak
        // out to the layer's corners, so the last stop is there twice.
        let edge: CGFloat = 0.98
        let disc = CAGradientLayer()
        disc.type = .radial
        disc.startPoint = CGPoint(x: 0.5, y: 0.5)
        disc.endPoint = CGPoint(x: 1, y: 1)
        disc.colors = (stops + stops.suffix(1)).map(\.color.cgColor)
        disc.locations = (stops.map { $0.at * edge } + [1]).map { $0 as NSNumber }
        disc.bounds = CGRect(x: 0, y: 0, width: reach * 2 / edge, height: reach * 2 / edge)
        disc.position = center
        return disc
    }

    /// Grows a disc from its centre to full size.
    static func spread(_ disc: CALayer, with others: [CAAnimation], delay: TimeInterval = 0) {
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 0.001
        grow.toValue = 1
        let group = CAAnimationGroup()
        group.animations = [grow] + others
        group.duration = duration
        group.timingFunction = pace
        group.beginTime = disc.convertTime(CACurrentMediaTime(), from: nil) + delay
        group.fillMode = .backwards
        disc.add(group, forKey: "spread")
    }
}

/// Sends out rings each time `pulses` goes up.
struct Ripples: NSViewRepresentable {
    let pulses: Int
    let center: CGPoint
    let reach: CGFloat
    let color: NSColor

    func makeCoordinator() -> Coordinator { Coordinator(sent: pulses) }

    func makeNSView(context: Context) -> RippleView { RippleView() }

    func updateNSView(_ view: RippleView, context: Context) {
        guard pulses != context.coordinator.sent else { return }
        context.coordinator.sent = pulses
        view.pulse(from: center, reach: reach, color: color)
    }

    final class Coordinator {
        var sent: Int
        init(sent: Int) { self.sent = sent }
    }
}
