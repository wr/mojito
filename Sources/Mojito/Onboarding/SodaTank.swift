import Foundation

/// The bubbles that carry emoji up through the drink. Points, origin top left.
struct SodaTank {
    struct Bubble: Identifiable, Equatable {
        let id: Int
        let glyph: String
        var position: CGPoint
        var velocity: CGVector
        let radius: CGFloat
        let phase: Double
        /// Time until it leaves the bottom of the glass.
        var delay: TimeInterval
        var age: TimeInterval = 0
        /// Set once it starts to burst.
        var popAge: TimeInterval?

        var isVisible: Bool { delay <= 0 }
        /// 0 while whole, 1 once it has burst.
        var pop: Double { popAge.map { min($0 / SodaTank.popDuration, 1) } ?? 0 }
        /// A gentle roll as it rises, in radians.
        var tilt: Double { sin(age * 1.1 + phase) * 0.22 }
    }

    static let popDuration: TimeInterval = 0.26
    /// Enough for a lively glass; also the size of the GPU buffer.
    static let capacity = 24
    private static let pointerReach: CGFloat = 70

    var size: CGSize
    private(set) var bubbles: [Bubble] = []
    private var nextID = 0
    private var random: SeededGenerator

    init(size: CGSize, seed: UInt64 = .random(in: .min ... .max)) {
        self.size = size
        random = SeededGenerator(state: seed)
    }

    /// Sends a handful of bubbles up from `floor`, each carrying `glyph`.
    mutating func release(_ glyph: String, count: Int, from floor: CGFloat? = nil, spread: TimeInterval = 1.1) {
        // Evenly spaced lanes with some jitter: pure chance clumps.
        let lane = size.width / CGFloat(max(count, 1))
        let order = Array(0..<count).shuffled(using: &random)
        for (turn, index) in order.enumerated() {
            let radius = CGFloat.random(in: 17...31, using: &random)
            let x = lane * (CGFloat(index) + .random(in: 0.22...0.78, using: &random))
            add(
                glyph,
                at: CGPoint(x: min(max(x, radius), size.width - radius), y: (floor ?? size.height) + radius + 4),
                radius: radius,
                delay: spread * Double(turn) / Double(max(count, 1))
            )
        }
    }

    /// One bubble that starts where something happened, such as at the caret.
    mutating func release(_ glyph: String, at origin: CGPoint) {
        add(glyph, at: origin, radius: 24, delay: 0)
    }

    private mutating func add(_ glyph: String, at position: CGPoint, radius: CGFloat, delay: TimeInterval) {
        if bubbles.count >= Self.capacity { bubbles.removeFirst() }
        bubbles.append(Bubble(
            id: nextID, glyph: glyph, position: position, velocity: .zero, radius: radius,
            phase: .random(in: 0...(2 * .pi), using: &random), delay: delay
        ))
        nextID += 1
    }

    /// Bursts the bubble under `point`, if there is one.
    @discardableResult
    mutating func pop(at point: CGPoint) -> Bool {
        guard let index = bubbles.lastIndex(where: {
            $0.isVisible && $0.popAge == nil
                && hypot($0.position.x - point.x, $0.position.y - point.y) <= $0.radius + 4
        }) else { return false }
        bubbles[index].popAge = 0
        return true
    }

    mutating func step(_ elapsed: TimeInterval, pointer: CGPoint? = nil) {
        // A stalled frame shouldn't teleport anything.
        let dt = min(max(elapsed, 0), 0.05)
        for i in bubbles.indices {
            guard bubbles[i].delay <= 0 else {
                bubbles[i].delay -= dt
                continue
            }
            var bubble = bubbles[i]
            bubble.age += dt
            if let popAge = bubble.popAge { bubble.popAge = popAge + dt }

            // Bigger bubbles rise faster, and all of them sway.
            let rise = 34 + bubble.radius * 1.1
            let sway = CGFloat(sin(bubble.age * 1.3 + bubble.phase)) * 11
            let ease = CGFloat(min(dt * 2.4, 1))
            bubble.velocity.dx += (sway - bubble.velocity.dx) * ease
            bubble.velocity.dy += (-rise - bubble.velocity.dy) * ease

            if let pointer {
                push(&bubble, awayFrom: pointer, reach: Self.pointerReach, strength: 520 * CGFloat(dt))
            }
            for j in bubbles.indices where j != i && bubbles[j].isVisible {
                push(&bubble, awayFrom: bubbles[j].position,
                     reach: bubble.radius + bubbles[j].radius + 3, strength: 300 * CGFloat(dt))
            }

            bubble.position.x += bubble.velocity.dx * CGFloat(dt)
            bubble.position.y += bubble.velocity.dy * CGFloat(dt)
            bubble.position.x = min(max(bubble.position.x, bubble.radius), size.width - bubble.radius)
            // Bursts as it breaks the surface.
            if bubble.popAge == nil, bubble.position.y < bubble.radius * 0.7 { bubble.popAge = 0 }
            bubbles[i] = bubble
        }
        bubbles.removeAll { ($0.popAge ?? 0) >= Self.popDuration }
    }

    private func push(_ bubble: inout Bubble, awayFrom point: CGPoint, reach: CGFloat, strength: CGFloat) {
        let dx = bubble.position.x - point.x, dy = bubble.position.y - point.y
        let distance = hypot(dx, dy)
        guard distance < reach, distance > 0.01 else { return }
        let force = (1 - distance / reach) * strength
        bubble.velocity.dx += dx / distance * force
        bubble.velocity.dy += dy / distance * force
    }
}

/// SplitMix64, so a tank can be replayed in tests.
struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
