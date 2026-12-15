import Foundation
import Testing
@testable import Mojito

@Suite("Focused element cache")
struct FocusedElementCacheTests {
    @Test("Reads of our own windows stay on the main thread")
    func ownProcessUsesMain() {
        #expect(FocusedElementCache.queue(for: getpid()) === DispatchQueue.main)
    }

    @Test("Reads of other apps stay off the main thread")
    func otherProcessesUseBackground() {
        #expect(FocusedElementCache.queue(for: 1) !== DispatchQueue.main)
    }
}
