import AppKit
import SwiftUI

/// Rings of light that spread from a point, all at one steady speed so the
/// gaps between them stay the same. Core Animation draws them, so they stay
/// smooth across a whole display and match inside and outside the window.
final class RippleView: NSView {
    static let duration: TimeInterval = 2.2
    static let travel = Animation.linear(duration: duration)
    private static let rings = 3
    private static let stagger: TimeInterval = 0.26
    /// From one ring to the next, as a share of how far they go. The glow
    /// behind the first ring takes as long to build up to full strength.
    static let gap = CGFloat(stagger / duration)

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
            let strength = 0.75 - 0.15 * Double(order)
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, strength, 0]
            fade.keyTimes = [0, 0.08, 1]
            CATransaction.begin()
            // Half as thick as the gap, and brightest near the front.
            let ring = Self.disc([clear, color, clear], center: center, reach: reach) {
                [1 - Self.gap * 0.5 / $0, 1 - Self.gap * 0.1 / $0, 1]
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
