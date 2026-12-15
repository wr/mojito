import CoreGraphics
import Testing
@testable import Mojito

struct SodaTankTests {
    private func tank() -> SodaTank { SodaTank(size: CGSize(width: 600, height: 372), seed: 7) }

    private func run(_ tank: inout SodaTank, seconds: Double, pointer: CGPoint? = nil) {
        for _ in 0..<Int(seconds * 60) { tank.step(1.0 / 60, pointer: pointer) }
    }

    @Test func bubblesRiseFromTheFloorAndLeaveThroughTheSurface() {
        var tank = tank()
        tank.release("🎉", count: 5)
        #expect(tank.bubbles.count == 5)
        #expect(tank.bubbles.allSatisfy { $0.position.y > 372 })
        run(&tank, seconds: 3)
        #expect(tank.bubbles.allSatisfy { $0.position.y < 372 })
        run(&tank, seconds: 12)
        #expect(tank.bubbles.isEmpty)
    }

    @Test func aShorterStageReleasesBubblesAtItsOwnEdge() {
        var tank = tank()
        tank.release("🎉", count: 4, from: 180)
        #expect(tank.bubbles.allSatisfy { $0.position.y > 180 && $0.position.y < 240 })
    }

    @Test func bubblesStayInsideTheGlass() {
        var tank = tank()
        tank.release("🎉", count: SodaTank.capacity)
        for _ in 0..<600 {
            tank.step(1.0 / 60, pointer: CGPoint(x: 20, y: 200))
            #expect(tank.bubbles.allSatisfy { $0.position.x >= $0.radius && $0.position.x <= 600 - $0.radius })
        }
    }

    @Test func neverHoldsMoreThanTheRendererCanDraw() {
        var tank = tank()
        for _ in 0..<10 { tank.release("🎉", count: 9) }
        #expect(tank.bubbles.count == SodaTank.capacity)
    }

    @Test func aClickBurstsTheBubbleUnderIt() {
        var tank = tank()
        tank.release("🎉", at: CGPoint(x: 300, y: 200))
        let missed = tank.pop(at: CGPoint(x: 100, y: 100))
        let hit = tank.pop(at: CGPoint(x: 305, y: 195))
        // Already bursting, so a second click goes through to the window.
        let again = tank.pop(at: CGPoint(x: 305, y: 195))
        #expect([missed, hit, again] == [false, true, false])
        run(&tank, seconds: SodaTank.popDuration + 0.1)
        #expect(tank.bubbles.isEmpty)
    }

    @Test func theSameSeedReplaysTheSameBubbles() {
        var first = tank(), second = tank()
        first.release("🎉", count: 6)
        second.release("🎉", count: 6)
        run(&first, seconds: 2)
        run(&second, seconds: 2)
        #expect(first.bubbles == second.bubbles)
    }

    @Test func aStalledFrameDoesNotTeleportAnything() {
        var tank = tank()
        tank.release("🎉", at: CGPoint(x: 300, y: 200))
        tank.step(30)
        #expect(abs((tank.bubbles.first?.position.y ?? 0) - 200) < 10)
    }
}
