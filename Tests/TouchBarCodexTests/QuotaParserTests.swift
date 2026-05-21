import Foundation
import Testing
@testable import TouchBarCodex

@Test func parsesLatestTokenCountRateLimitSnapshot() throws {
    let jsonl = """
    {"timestamp":"2026-05-21T14:00:00.000Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":10.0,"window_minutes":300,"resets_at":1779390003},"secondary":{"used_percent":2.0,"window_minutes":10080,"resets_at":1779976803}}}}
    {"timestamp":"2026-05-21T14:17:48.124Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":8.0,"window_minutes":300,"resets_at":1779390003},"secondary":{"used_percent":1.0,"window_minutes":10080,"resets_at":1779976803}}}}
    """

    let snapshot = try #require(QuotaParser.latestSnapshot(in: jsonl))

    #expect(snapshot.primaryUsedPercent == 8.0)
    #expect(snapshot.secondaryUsedPercent == 1.0)
    #expect(snapshot.primaryResetAt.timeIntervalSince1970 == 1_779_390_003)
    #expect(snapshot.secondaryResetAt.timeIntervalSince1970 == 1_779_976_803)
}

@Test func ignoresMalformedAndNonTokenCountLines() throws {
    let jsonl = """
    {"type":"event_msg","payload":{"type":"agent_message"}}
    {"type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":25.0,"window_minutes":300,"resets_at":1779390003},"secondary":{"used_percent":50.0,"window_minutes":10080,"resets_at":1779976803}}}}
    {"type":"event_msg","payload":{"type":"token_count","rate_limits":
    """

    let snapshot = try #require(QuotaParser.latestSnapshot(in: jsonl))

    #expect(snapshot.primaryUsedPercent == 25.0)
    #expect(snapshot.secondaryUsedPercent == 50.0)
}

@Test func returnsNilWhenRateLimitShapeIsUnavailable() {
    let jsonl = """
    {"type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":1.0}}}}
    """

    #expect(QuotaParser.latestSnapshot(in: jsonl) == nil)
}
