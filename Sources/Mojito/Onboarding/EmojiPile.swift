import SpriteKit
import SwiftUI

/// Emoji that rain down around the app icon on the last screen. They pile up on
/// the bottom edge, and can be picked up, thrown and shaken about.
struct EmojiPile: NSViewRepresentable {
    /// The first time the icon lands, the rain starts. After that, the pile jumps.
    let landings: Int
    let hops: Int
    /// The icon stands in the middle of the bottom edge.
    let iconSide: CGFloat

    /// How much of the app icon's side is empty, at each edge.
    nonisolated static let iconMargin: CGFloat = 0.09

    func makeNSView(context: Context) -> EmojiPileView { EmojiPileView(iconSide: iconSide) }

    func updateNSView(_ view: EmojiPileView, context: Context) {
        view.pile.hops = hops
        view.pile.landings = landings
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: EmojiPileView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

final class EmojiPileView: SKView {
    let pile: EmojiPileScene

    init(iconSide: CGFloat) {
        pile = EmojiPileScene(iconSide: iconSide)
        super.init(frame: .zero)
        allowsTransparency = true
        presentScene(pile)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Dragging an emoji shouldn't drag the window. Anywhere else still does.
    override var mouseDownCanMoveWindow: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let superview, pile.emoji(at: pile.convertPoint(fromView: convert(point, from: superview))) != nil else { return nil }
        return self
    }

    override func mouseDown(with event: NSEvent) {
        pile.grab(at: event.location(in: pile))
        if pile.isHolding { NSCursor.closedHand.set() }
    }

    override func mouseDragged(with event: NSEvent) { pile.drag(to: event.location(in: pile)) }

    override func mouseUp(with event: NSEvent) {
        pile.letGo()
        showCursor(for: event)
    }

    override func mouseMoved(with event: NSEvent) {
        pile.brush(at: event.location(in: pile), by: CGVector(dx: event.deltaX, dy: -event.deltaY))
        showCursor(for: event)
    }

    override func mouseExited(with event: NSEvent) { if !pile.isHolding { NSCursor.arrow.set() } }

    private func showCursor(for event: NSEvent) {
        let location = event.location(in: pile)
        if pile.emoji(at: location) != nil {
            NSCursor.openHand.set()
        } else if !pile.isOnIcon(location) {
            NSCursor.arrow.set()
        }
    }
}

final class EmojiPileScene: SKScene {
    var landings = 0 {
        didSet {
            guard landings > oldValue else { return }
            if oldValue == 0 { rain() } else { jump() }
        }
    }

    var hops = 0 {
        didSet { if hops > oldValue { tossFromIcon() } }
    }

    var isHolding: Bool { held != nil }

    private let iconSide: CGFloat
    private var held: SKNode?
    private var hand = CGPoint.zero
    private var windowOrigin: CGPoint?

    private enum Category {
        static let emoji: UInt32 = 1
        static let walls: UInt32 = 2
        static let icon: UInt32 = 4
    }

    private static let fastest: CGFloat = 1500

    init(iconSide: CGFloat) {
        self.iconSide = iconSide
        super.init(size: CGSize(width: OnboardingStage.size.width, height: OnboardingStep.ready.stageHeight))
        // Keeps its size while the view doesn't have one yet.
        scaleMode = .fill
        backgroundColor = .clear
        physicsWorld.gravity = CGVector(dx: 0, dy: -9.8)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMove(to view: SKView) {
        // Tall enough for them to fall in, and for a good throw to come back.
        let walls = CGMutablePath()
        walls.move(to: CGPoint(x: 0, y: 4000))
        walls.addLine(to: .zero)
        walls.addLine(to: CGPoint(x: size.width, y: 0))
        walls.addLine(to: CGPoint(x: size.width, y: 4000))
        let body = SKPhysicsBody(edgeChainFrom: walls)
        body.categoryBitMask = Category.walls
        body.friction = 0.6
        physicsBody = body

        let icon = SKNode()
        icon.position = CGPoint(x: iconFrame.midX, y: iconFrame.midY)
        icon.physicsBody = SKPhysicsBody(polygonFrom: CGPath(
            roundedRect: iconFrame.offsetBy(dx: -iconFrame.midX, dy: -iconFrame.midY),
            cornerWidth: iconFrame.width * 0.23, cornerHeight: iconFrame.width * 0.23, transform: nil
        ))
        icon.physicsBody?.isDynamic = false
        icon.physicsBody?.categoryBitMask = Category.icon
        addChild(icon)
    }

    /// What's drawn of the app icon, which has a margin around it.
    private var iconFrame: CGRect {
        let side = iconSide * (1 - 2 * EmojiPile.iconMargin)
        return CGRect(x: (size.width - side) / 2, y: 0, width: side, height: side)
    }

    // MARK: - Rain

    private static let glyphs = [
        "🎉", "👋", "🚕", "😂", "❤️", "🔥", "🍋", "🌿", "🧊", "✨", "🥳", "👀", "🍉", "🌮", "🍕", "🐙",
        "🪴", "💡", "🥑", "👏", "😎", "🪩", "🍓", "🦖", "★", "⌘",
    ]
    private static let toned: Set = ["👋", "👏"]

    private var emoji: [SKNode] { children.filter { $0.physicsBody?.categoryBitMask == Category.emoji } }

    private func rain() {
        for (index, glyph) in Self.glyphs.shuffled().enumerated() {
            run(.wait(forDuration: 0.1 + Double(index) * 0.045)) { [weak self] in
                self?.drop(Self.toned.contains(glyph) ? SkinTone.current.apply(to: glyph) : glyph)
            }
        }
    }

    private func drop(_ glyph: String) {
        let diameter = CGFloat.random(in: 36...50)
        guard let texture = Self.texture(glyph, side: diameter, scale: view?.window?.backingScaleFactor ?? 2) else { return }
        let node = SKSpriteNode(texture: texture, size: CGSize(width: diameter * 1.25, height: diameter * 1.25))
        node.position = CGPoint(x: .random(in: 30...(size.width - 30)), y: size.height + diameter)
        node.zRotation = .random(in: -0.6...0.6)

        let body = SKPhysicsBody(circleOfRadius: diameter * 0.47)
        body.categoryBitMask = Category.emoji
        body.collisionBitMask = Category.emoji | Category.walls | Category.icon
        body.restitution = 0.4
        body.friction = 0.6
        body.angularDamping = 0.6
        body.velocity = CGVector(dx: .random(in: -60...60), dy: -220)
        body.angularVelocity = .random(in: -3...3)
        node.physicsBody = body
        addChild(node)
    }

    /// The icon came down next to them. The closest jump highest.
    private func jump() {
        for node in emoji where node !== held && node.position.y < iconFrame.maxY {
            let closeness = 1 - min(abs(node.position.x - iconFrame.midX) / (size.width / 2), 1)
            push(node, by: CGVector(dx: .random(in: -40...40), dy: 120 + 260 * closeness))
        }
    }

    /// The ones on top of the icon go up ahead of it.
    private func tossFromIcon() {
        let top = iconFrame.insetBy(dx: -8, dy: 0)
        for node in emoji where node !== held && node.position.y > top.maxY && (top.minX...top.maxX).contains(node.position.x) {
            push(node, by: CGVector(dx: .random(in: -90...90), dy: 560))
        }
    }

    private static func texture(_ glyph: String, side: CGFloat, scale: CGFloat) -> SKTexture? {
        let isSymbol = ["★", "⌘"].contains(glyph)
        let text = Text(verbatim: glyph)
            .font(.system(size: side * (isSymbol ? 0.9 : 0.86), weight: .bold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(isSymbol ? 0.28 : 0.16), radius: 2, y: 1)
            .fixedSize()
            .frame(width: side * 1.25, height: side * 1.25)
        let renderer = ImageRenderer(content: text)
        renderer.scale = scale
        return renderer.cgImage.map(SKTexture.init(cgImage:))
    }

    // MARK: - Playing with them

    func emoji(at point: CGPoint) -> SKNode? {
        emoji.last { hypot($0.position.x - point.x, $0.position.y - point.y) < $0.frame.width * 0.45 }
    }

    func isOnIcon(_ point: CGPoint) -> Bool { iconFrame.contains(point) }

    func grab(at point: CGPoint) {
        held = emoji(at: point)
        hand = point
        held?.physicsBody?.affectedByGravity = false
    }

    func drag(to point: CGPoint) { hand = point }

    /// Keeps the speed it was being moved at.
    func letGo() {
        held?.physicsBody?.affectedByGravity = true
        held = nil
    }

    /// The pointer nudges whatever it passes over.
    func brush(at point: CGPoint, by delta: CGVector) {
        for node in emoji where hypot(node.position.x - point.x, node.position.y - point.y) < 34 {
            push(node, by: CGVector(dx: delta.dx * 14, dy: delta.dy * 14 + abs(delta.dx) * 5))
        }
    }

    private func push(_ node: SKNode, by change: CGVector) {
        guard let body = node.physicsBody else { return }
        func limited(_ speed: CGFloat) -> CGFloat { min(max(speed, -Self.fastest), Self.fastest) }
        body.velocity = CGVector(dx: limited(body.velocity.dx + change.dx), dy: limited(body.velocity.dy + change.dy))
    }

    override func update(_ currentTime: TimeInterval) {
        let origin = view?.window?.frame.origin
        if let origin, let last = windowOrigin, origin != last {
            // The window moved from under them.
            for node in emoji where node !== held {
                push(node, by: CGVector(dx: (last.x - origin.x) * 9, dy: (last.y - origin.y) * 9))
            }
        }
        windowOrigin = origin

        if let held, let body = held.physicsBody {
            body.velocity = .zero
            push(held, by: CGVector(dx: (hand.x - held.position.x) * 22, dy: (hand.y - held.position.y) * 22))
        }
    }
}
