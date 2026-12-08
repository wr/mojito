import Foundation
import Testing
@testable import Mojito

/// The usage-stats toggle must strip everything but the base ping, and the
/// server tells the two apart by whether `features` is present.
@MainActor
struct TelemetryPayloadTests {

    private static let pending = TelemetryStore.Pending(
        emoji: ["1F600": 3], emojiTotal: 3, symbol: 1, gif: 2, emoticon: 4, eggs: 0, quickAccess: 5
    )

    private static let baseKeys: Set<String> = ["v", "os", "arch", "lang", "app"]

    @Test func usageStatsOffSendsOnlyTheBasePing() {
        let payload = TelemetryUploader.shared.makePayload(pending: Self.pending, includeUsageStats: false)
        #expect(Set(payload.keys).isSubset(of: Self.baseKeys))
        #expect(payload["v"] as? Int == 1)
        #expect(payload["os"] != nil && payload["arch"] != nil && payload["lang"] != nil)
    }

    @Test func usageStatsOnAddsTheDetail() {
        let payload = TelemetryUploader.shared.makePayload(pending: Self.pending, includeUsageStats: true)
        #expect(Set(payload.keys).isSuperset(of: ["v", "os", "arch", "lang", "features", "totals", "skinTone", "eggs", "favoritesCount", "emoji"]))
        #expect((payload["totals"] as? [String: Int])?["quickAccess"] == 5)
        #expect((payload["emoji"] as? [String: Int]) == ["1F600": 3])
    }
}
