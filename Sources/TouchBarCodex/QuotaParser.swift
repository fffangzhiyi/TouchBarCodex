import Foundation

enum QuotaParser {
    static func latestSnapshot(in jsonl: String, capturedAt: Date = Date()) -> QuotaSnapshot? {
        var latest: QuotaSnapshot?

        for line in jsonl.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let snapshot = snapshot(fromLine: String(line), capturedAt: capturedAt) else {
                continue
            }

            latest = snapshot
        }

        return latest
    }

    static func snapshot(fromLine line: String, capturedAt: Date = Date()) -> QuotaSnapshot? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = object["payload"] as? [String: Any],
              payload["type"] as? String == "token_count",
              let rateLimits = payload["rate_limits"] as? [String: Any] else {
            return nil
        }

        let resolvedCapturedAt = eventTimestamp(from: object) ?? capturedAt
        let info = payload["info"] as? [String: Any]
        return snapshot(fromRateLimits: rateLimits, info: info, capturedAt: resolvedCapturedAt)
    }

    static func snapshot(fromCodexRateLimitLogBody body: String, capturedAt: Date) -> QuotaSnapshot? {
        guard let eventRange = body.range(of: "websocket event: "),
              let jsonStart = body[eventRange.upperBound...].firstIndex(of: "{") else {
            return nil
        }

        let jsonText = String(body[jsonStart...])
        guard let data = jsonText.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["type"] as? String == "codex.rate_limits",
              let rateLimits = object["rate_limits"] as? [String: Any] else {
            return nil
        }

        return snapshot(fromRateLimits: rateLimits, info: nil, capturedAt: capturedAt)
    }

    private static func snapshot(fromRateLimits rateLimits: [String: Any], info: [String: Any]?, capturedAt: Date) -> QuotaSnapshot? {
        guard let primary = rateLimits["primary"] as? [String: Any],
              let secondary = rateLimits["secondary"] as? [String: Any],
              let primaryUsedPercent = doubleValue(primary["used_percent"]),
              let secondaryUsedPercent = doubleValue(secondary["used_percent"]),
              let primaryWindowMinutes = intValue(primary["window_minutes"]),
              let secondaryWindowMinutes = intValue(secondary["window_minutes"]),
              primaryWindowMinutes == 300,
              secondaryWindowMinutes == 10080,
              let primaryResetTimestamp = timeIntervalValue(primary["resets_at"] ?? primary["reset_at"]),
              let secondaryResetTimestamp = timeIntervalValue(secondary["resets_at"] ?? secondary["reset_at"]) else {
            return nil
        }

        return QuotaSnapshot(
            primaryUsedPercent: primaryUsedPercent,
            primaryResetAt: Date(timeIntervalSince1970: primaryResetTimestamp),
            secondaryUsedPercent: secondaryUsedPercent,
            secondaryResetAt: Date(timeIntervalSince1970: secondaryResetTimestamp),
            contextUsedTokens: contextUsedTokens(from: info),
            contextWindowTokens: doubleValue(info?["model_context_window"]),
            capturedAt: capturedAt
        )
    }

    private static func contextUsedTokens(from info: [String: Any]?) -> Double? {
        guard let totalUsage = info?["total_token_usage"] as? [String: Any] else {
            return nil
        }

        return doubleValue(totalUsage["total_tokens"])
    }

    private static func eventTimestamp(from object: [String: Any]) -> Date? {
        guard let timestamp = object["timestamp"] as? String else {
            return nil
        }

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: timestamp)
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let double = value as? Double {
            return double
        }

        if let number = value as? NSNumber {
            return number.doubleValue
        }

        return nil
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let int = value as? Int {
            return int
        }

        if let number = value as? NSNumber {
            return number.intValue
        }

        return nil
    }

    private static func timeIntervalValue(_ value: Any?) -> TimeInterval? {
        if let interval = value as? TimeInterval {
            return interval
        }

        if let number = value as? NSNumber {
            return number.doubleValue
        }

        return nil
    }
}
