import CoreGraphics
import Testing
@testable import Mojito

struct PanelPositionerTests {
    private let screen = CGRect(x: 0, y: 0, width: 600, height: 400)
    private let size = CGSize(width: 280, height: 209)

    private func frame(x: CGFloat, y: CGFloat) -> CGRect {
        PanelPositioner.frame(anchor: CGRect(x: x, y: y, width: 0, height: 16), size: size, in: screen, clampMinY: true)
    }

    @Test func opensJustBelowTheInsertionPoint() {
        #expect(frame(x: 100, y: 300) == CGRect(x: 100, y: 300 - 6 - 209, width: 280, height: 209))
    }

    @Test func opensAboveWhenThereIsNoRoomBelow() {
        #expect(frame(x: 100, y: 60) == CGRect(x: 100, y: 60 + 16 + 6, width: 280, height: 209))
    }

    @Test func staysOnScreenSideways() {
        #expect(frame(x: 500, y: 300).maxX == 592)
    }
}
