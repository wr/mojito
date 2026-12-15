import AppKit
import SwiftUI

/// Rings of light that spread from a point. Core Animation draws them, so they
/// stay smooth across a whole display and match inside and outside the window.
///
/// They speed up and swell on the way: with equal gaps all the way out, the
/// rings look as if they bunch up once the circles are large.
final class RippleView: NSView {
    static let duration: TimeInterval = 2.2
    private static let rings = 3
    private static let stagger: TimeInterval = 0.6
    /// Until the last ring is too faint to see.
    static let run = duration + stagger

    /// The speed at the start, where 1 is the average. It rises evenly to 2 minus this.
    private static let launch = 0.6
    /// The curve that does that, for both animation systems.
    private static let curve = (x1: 1.0 / 3, y1: launch / 3, x2: 2.0 / 3, y2: (1 + launch) / 3)
    static let travel = Animation.timingCurve(curve.x1, curve.y1, curve.x2, curve.y2, duration: duration)

    /// How far behind its front the glow is at full strength, as a share of the
    /// whole distance, once it has gone `progress` of the way.
    static func front(at progress: CGFloat) -> CGFloat {
        0.26 / duration * (launch * launch + 4 * (1 - launch) * progress).squareRoot()
    }

    /// How thick a ring is there, on the same scale.
    private static func thickness(at progress: CGFloat) -> CGFloat { 0.14 + 0.32 * progress }

    /// How strong a ring is there. It's gone before the corners of the display,
    /// and very faint by the sides.
    private static func strength(at progress: CGFloat) -> CGFloat {
        min(progress / 0.08, 1) * pow(cos(min(progress / 0.75, 1) * .pi / 2), 2)
    }

    /// Across a ring, from its back to its front: where each stop is and how
    /// strong. Both edges ease to nothing.
    private static let profile = (0...8).map { step in
        let across = CGFloat(step) / 8
        return (across: across, strength: pow(sin(across * .pi), 2))
    }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func pulse(from center: CGPoint, reach: CGFloat, color: NSColor) {
        let colors = Self.profile.map { color.withAlphaComponent(color.alphaComponent * $0.strength) }
        for order in 0..<Self.rings {
            let peak = 0.75 - 0.15 * CGFloat(order)
            let steps = (0...25).map { CGFloat($0) / 25 }
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = steps.map { peak * Self.strength(at: $0) }
            fade.keyTimes = steps.map { $0 as NSNumber }
            CATransaction.begin()
            let ring = Self.disc(colors, center: center, reach: reach) { size in
                Self.profile.map { 1 - Self.thickness(at: size) * (1 - $0.across) / size }
            }
            ring.opacity = 0
            CATransaction.setCompletionBlock { ring.removeFromSuperlayer() }
            layer?.addSublayer(ring)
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
    /// - Parameter stops: where the colours go once it has grown to a given
    ///   share of its size, so an edge can keep its thickness.
    static func disc(_ colors: [NSColor], center: CGPoint, reach: CGFloat, stops: (CGFloat) -> [CGFloat]) -> CAGradientLayer {
        // Core Animation lets a little of the colour before the last stop leak
        // out to the layer's corners, so the last stop is there twice.
        let edge: CGFloat = 0.98
        let disc = CAGradientLayer()
        disc.type = .radial
        disc.startPoint = CGPoint(x: 0.5, y: 0.5)
        disc.endPoint = CGPoint(x: 1, y: 1)
        disc.colors = (colors + colors.suffix(1)).map(\.cgColor)
        disc.bounds = CGRect(x: 0, y: 0, width: reach * 2 / edge, height: reach * 2 / edge)
        disc.position = center

        // Closer together at the start, where the stops move fastest.
        let sizes = (1...24).map { pow(CGFloat($0) / 24, 2) }
        let locations = sizes.map { size in (stops(size).map { max($0, 0) * edge } + [1]).map { $0 as NSNumber } }
        disc.locations = locations.last
        let settle = CAKeyframeAnimation(keyPath: "locations")
        settle.values = [locations[0]] + locations
        settle.keyTimes = [0] + sizes.map { $0 as NSNumber }
        disc.setValue(settle, forKey: "settle")
        return disc
    }

    /// Grows a disc from its centre to full size.
    static func spread(_ disc: CAGradientLayer, with others: [CAAnimation] = [], delay: TimeInterval = 0) {
        let grow = CABasicAnimation(keyPath: "transform.scale")
        grow.fromValue = 0.001
        grow.toValue = 1
        let group = CAAnimationGroup()
        group.animations = [grow, disc.value(forKey: "settle") as? CAAnimation].compactMap { $0 } + others
        group.duration = duration
        group.timingFunction = CAMediaTimingFunction(controlPoints: Float(curve.x1), Float(curve.y1), Float(curve.x2), Float(curve.y2))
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
