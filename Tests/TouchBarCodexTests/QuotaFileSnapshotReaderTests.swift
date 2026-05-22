import Foundation
import Testing
@testable import TouchBarCodex

@Test func findsLatestTokenCountBeforeLargeTrailingContent() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("jsonl")
    defer {
        try? FileManager.default.removeItem(at: fileURL)
    }

    let tokenCountLine = """
    {"timestamp":"2026-05-22T14:33:30.961Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":7992946},"model_context_window":258400},"rate_limits":{"primary":{"used_percent":31.0,"window_minutes":300,"resets_at":1779461743},"secondary":{"used_percent":28.0,"window_minutes":10080,"resets_at":1779976802}}}}
    """
    let trailingContent = String(repeating: "x", count: 300_000)
    let fileText = """
    {"type":"event_msg","payload":{"type":"agent_message","message":"before"}}
    \(tokenCountLine)
    {"type":"response_item","payload":{"type":"function_call_output","output":"\(trailingContent)"}}
    """
    try fileText.write(to: fileURL, atomically: true, encoding: .utf8)

    let snapshot = try #require(QuotaFileSnapshotReader.latestSnapshot(filePath: fileURL.path))

    #expect(snapshot.primaryUsedPercent == 31)
    #expect(snapshot.secondaryUsedPercent == 28)
    #expect(snapshot.contextUsedTokens == 7_992_946)
    #expect(snapshot.contextWindowTokens == 258_400)
}

@Test func findsContextSnapshotWhenRateLimitsAreBroken() throws {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension("jsonl")
    defer {
        try? FileManager.default.removeItem(at: fileURL)
    }

    let tokenCountWithInfoOnly = """
    {"timestamp":"2026-05-22T14:33:30.961Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":50000},"model_context_window":200000}}}
    """
    let fileText = """
    {"type":"event_msg","payload":{"type":"agent_message","message":"before"}}
    \(tokenCountWithInfoOnly)
    {"type":"response_item","payload":{"type":"function_call_output","output":"trailing content"}}
    """
    try fileText.write(to: fileURL, atomically: true, encoding: .utf8)

    let snapshot = try #require(QuotaFileSnapshotReader.latestContextSnapshot(filePath: fileURL.path))

    #expect(snapshot.contextUsedTokens == 50_000)
    #expect(snapshot.contextWindowTokens == 200_000)
    #expect(snapshot.isContextOnly)
}
