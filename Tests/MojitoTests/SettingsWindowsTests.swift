import CoreGraphics
import Testing
@testable import Mojito

/// Window lists as System Settings on macOS 27.3 produces them, front to back.
struct SettingsWindowsTests {
    private let main = SettingsWindows.Window(layer: 0, frame: CGRect(x: 600, y: 150, width: 740, height: 522))

    private func showing(_ front: [SettingsWindows.Window]) -> SettingsWindows.Showing? {
        SettingsWindows.resolve(front + [main], primaryHeight: 1440)?.showing
    }

    @Test func findsThePaneAndFlipsItToScreenCoordinates() {
        let windows = SettingsWindows.resolve([main], primaryHeight: 1440)
        #expect(windows?.frame == CGRect(x: 600, y: 768, width: 740, height: 522))
        #expect(windows?.showing == .pane)
    }

    @Test func nothingWithoutAMainWindow() {
        #expect(SettingsWindows.resolve([], primaryHeight: 1440) == nil)
        #expect(SettingsWindows.resolve([.init(layer: 101, frame: CGRect(x: 0, y: 0, width: 300, height: 400))],
                                        primaryHeight: 1440) == nil)
    }

    @Test func readsTheStepFromWhatIsInFront() {
        #expect(showing([.init(layer: 101, frame: CGRect(x: 700, y: 400, width: 260, height: 120))]) == .adding)
        #expect(showing([.init(layer: 0, frame: CGRect(x: 530, y: 200, width: 880, height: 448))]) == .adding)
        #expect(showing([.init(layer: 8, frame: CGRect(x: 530, y: 200, width: 880, height: 448))]) == .adding)
        #expect(showing([.init(layer: 0, frame: CGRect(x: 755, y: 220, width: 430, height: 269))]) == .choosing)
        #expect(showing([.init(layer: 0, frame: CGRect(x: 755, y: 180, width: 430, height: 733))]) == .warnings)
    }

    @Test func ignoresTooltipsAndOtherScraps() {
        #expect(showing([.init(layer: 25, frame: CGRect(x: 755, y: 220, width: 60, height: 20))]) == .pane)
    }

    private let panel = CGSize(width: 268, height: 300)
    private let visible = CGRect(x: 0, y: 70, width: 1512, height: 880)

    @Test func docksOnTheRightWhenThereIsRoom() {
        let origin = SettingsWindows.dock(panel, beside: CGRect(x: 300, y: 300, width: 740, height: 522), in: visible)
        #expect(origin == CGPoint(x: 1052, y: 470))
    }

    @Test func docksOnTheLeftWhenTheRightIsFull() {
        let origin = SettingsWindows.dock(panel, beside: CGRect(x: 700, y: 300, width: 740, height: 522), in: visible)
        #expect(origin.x == 420)
    }

    @Test func staysOnScreenWhenNeitherSideFits() {
        let narrow = CGRect(x: 0, y: 70, width: 1000, height: 700)
        let origin = SettingsWindows.dock(panel, beside: CGRect(x: 130, y: 20, width: 740, height: 522), in: narrow)
        #expect(origin.x == 720)
        #expect(origin.y >= narrow.minY)
        #expect(origin.y + panel.height <= narrow.maxY)
    }
}
