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

@Test func usesEventTimestampFromTokenCountLine() throws {
    let line = """
    {"timestamp":"2026-05-22T05:27:18.364Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":22.0,"window_minutes":300,"resets_at":1779430554},"secondary":{"used_percent":18.0,"window_minutes":10080,"resets_at":1779976803}}}}
    """

    let snapshot = try #require(QuotaParser.snapshot(fromLine: line))

    #expect(snapshot.capturedAt == Date(timeIntervalSince1970: 1_779_427_638.364))
}

@Test func parsesContextWindowFromTokenCountLine() throws {
    let line = """
    {"timestamp":"2026-05-22T05:53:30.661Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":129200},"model_context_window":258400},"rate_limits":{"primary":{"used_percent":22.0,"window_minutes":300,"resets_at":1779430554},"secondary":{"used_percent":18.0,"window_minutes":10080,"resets_at":1779976803}}}}
    """

    let snapshot = try #require(QuotaParser.snapshot(fromLine: line))

    #expect(snapshot.contextUsedTokens == 129_200)
    #expect(snapshot.contextWindowTokens == 258_400)
}

@Test func parsesCodexRateLimitLogBody() throws {
    let body = #"""
    session_loop: websocket event: {"type":"codex.rate_limits","plan_type":"plus","rate_limits":{"allowed":true,"limit_reached":false,"primary":{"used_percent":22,"window_minutes":300,"reset_after_seconds":2915,"reset_at":1779430554},"secondary":{"used_percent":18,"window_minutes":10080,"reset_after_seconds":549163,"reset_at":1779976803}},"code_review_rate_limits":null,"additional_rate_limits":null,"credits":null,"promo":null}
    """#

    let snapshot = try #require(
        QuotaParser.snapshot(
            fromCodexRateLimitLogBody: body,
            capturedAt: Date(timeIntervalSince1970: 1_779_427_638)
        )
    )

    #expect(snapshot.primaryUsedPercent == 22)
    #expect(snapshot.secondaryUsedPercent == 18)
    #expect(snapshot.contextUsedTokens == nil)
    #expect(snapshot.contextWindowTokens == nil)
    #expect(snapshot.primaryResetAt.timeIntervalSince1970 == 1_779_430_554)
}

@Test func relaxesWindowMinutesEqualityCheck() throws {
    let line = """
    {"timestamp":"2026-05-22T14:00:00.000Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":50.0,"window_minutes":600,"resets_at":1779461743},"secondary":{"used_percent":30.0,"window_minutes":20160,"resets_at":1779976803}}}}
    """

    let snapshot = try #require(QuotaParser.snapshot(fromLine: line))

    #expect(snapshot.primaryUsedPercent == 50.0)
    #expect(snapshot.primaryWindowMinutes == 600)
    #expect(snapshot.secondaryUsedPercent == 30.0)
    #expect(snapshot.secondaryWindowMinutes == 20160)
}

@Test func contextSnapshotExtractsContextIndependentlyOfRateLimits() throws {
    let line = """
    {"timestamp":"2026-05-22T14:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":50000},"model_context_window":200000}}}
    """

    let snapshot = try #require(QuotaParser.contextSnapshot(fromLine: line))

    #expect(snapshot.contextUsedTokens == 50_000)
    #expect(snapshot.contextWindowTokens == 200_000)
    #expect(snapshot.isContextOnly)
}

@Test func contextSnapshotReturnsNilWhenNoInfo() {
    let line = """
    {"timestamp":"2026-05-22T14:00:00.000Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":50.0,"window_minutes":300,"resets_at":1779461743}}}}
    """

    #expect(QuotaParser.contextSnapshot(fromLine: line) == nil)
}

@Test func parsesOAuthWhamResponse() throws {
    let json = """
    {"rate_limit":{"primary_window":{"used_percent":1,"limit_window_seconds":18000,"reset_at":1779482675},"secondary_window":{"used_percent":30,"limit_window_seconds":604800,"reset_at":1779976803}}}
    """
    let data = try #require(json.data(using: .utf8))

    let snapshot = try #require(QuotaParser.snapshot(fromOAuthResponse: data))

    #expect(snapshot.primaryUsedPercent == 1)
    #expect(snapshot.primaryWindowMinutes == 300)
    #expect(snapshot.secondaryUsedPercent == 30)
    #expect(snapshot.secondaryWindowMinutes == 10080)
}

@Test func parsesOAuthResponseWithTopLevelRateLimits() throws {
    let json = """
    {"rate_limits":{"primary":{"used_percent":8.0,"window_minutes":300,"resets_at":1779461743},"secondary":{"used_percent":22.0,"window_minutes":10080,"resets_at":1779976803}}}
    """
    let data = try #require(json.data(using: .utf8))

    let snapshot = try #require(QuotaParser.snapshot(fromOAuthResponse: data))

    #expect(snapshot.primaryUsedPercent == 8.0)
    #expect(snapshot.secondaryUsedPercent == 22.0)
}
