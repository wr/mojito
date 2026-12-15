import Foundation
import Testing
@testable import Mojito

struct DesktopPictureTests {
    private let home = URL(fileURLWithPath: "/Users/someone")

    private func canRead(_ path: String) -> Bool {
        DesktopPicture.canRead(URL(fileURLWithPath: path), home: home)
    }

    @Test func readsPicturesThatNeedNoPermission() {
        #expect(canRead("/System/Library/CoreServices/DefaultDesktop.heic"))
        #expect(canRead("/System/Library/Desktop Pictures/Sonoma.heic"))
        #expect(canRead("/Users/someone/Pictures/lake.png"))
    }

    /// Opening any of these would bring up a macOS permission prompt.
    @Test func leavesProtectedPlacesAlone() {
        #expect(!canRead("/Users/someone/Desktop/lake.png"))
        #expect(!canRead("/Users/someone/Documents/lake.png"))
        #expect(!canRead("/Users/someone/Downloads/lake.png"))
        #expect(!canRead("/Users/someone/Library/Mobile Documents/com~apple~CloudDocs/lake.png"))
        #expect(!canRead("/Users/someone/Pictures/Photos Library.photoslibrary/originals/1/lake.heic"))
        #expect(!canRead("/Users/someone/Pictures/../Documents/lake.png"))
        #expect(!canRead("/Users/someoneelse/Pictures/lake.png"))
        #expect(!canRead("/Volumes/Backup/lake.png"))
    }

    @Test func fallsBackToTheStandardPicture() {
        #expect(DesktopPicture.load(nil) != nil)
        #expect(DesktopPicture.load(URL(fileURLWithPath: "/System/Library/nothing-here.heic")) != nil)
    }
}
