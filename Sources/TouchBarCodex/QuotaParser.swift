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

    static func contextSnapshot(fromLine line: String, capturedAt: Date = Date()) -> QuotaSnapshot? {
        guard let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = object["payload"] as? [String: Any],
              payload["type"] as? String == "token_count" else {
            return nil
        }

        let info = payload["info"] as? [String: Any]
        let used = contextUsedTokens(from: info)
        let window = doubleValue(info?["model_context_window"])
        guard used != nil || window != nil else {
            return nil
        }

        let resolvedCapturedAt = eventTimestamp(from: object) ?? capturedAt
        return QuotaSnapshot(
            primaryUsedPercent: 0,
            primaryResetAt: Date.distantFuture,
            primaryWindowMinutes: 0,
            secondaryUsedPercent: 0,
            secondaryResetAt: Date.distantFuture,
            secondaryWindowMinutes: 0,
            contextUsedTokens: used,
            contextWindowTokens: window,
            capturedAt: resolvedCapturedAt
        )
    }

    static func snapshot(fromOAuthResponse data: Data, capturedAt: Date = Date()) -> QuotaSnapshot? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let rateLimits: [String: Any]
        if let rl = object["rate_limit"] as? [String: Any] {
            rateLimits = normalizeOAuthRateLimits(rl)
        } else if let wham = object["wham"] as? [String: Any] {
            rateLimits = wham
        } else if let rl = object["rate_limits"] as? [String: Any] {
            rateLimits = rl
        } else {
            return nil
        }

        return snapshot(fromRateLimits: rateLimits, info: nil, capturedAt: capturedAt)
    }

    private static func normalizeOAuthRateLimits(_ rl: [String: Any]) -> [String: Any] {
        var normalized = [String: Any]()

        if let pw = rl["primary_window"] as? [String: Any] {
            normalized["primary"] = normalizeOAuthWindow(pw)
        }
        if let sw = rl["secondary_window"] as? [String: Any] {
            normalized["secondary"] = normalizeOAuthWindow(sw)
        }

        return normalized
    }

    private static func normalizeOAuthWindow(_ window: [String: Any]) -> [String: Any] {
        var normalized = [String: Any]()
        normalized["used_percent"] = doubleValue(window["used_percent"])
        normalized["resets_at"] = timeIntervalValue(window["reset_at"])
        if let seconds = doubleValue(window["limit_window_seconds"]) {
            normalized["window_minutes"] = Int(seconds / 60)
        }
        return normalized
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
              let primaryResetTimestamp = timeIntervalValue(primary["resets_at"] ?? primary["reset_at"]),
              let secondaryResetTimestamp = timeIntervalValue(secondary["resets_at"] ?? secondary["reset_at"]) else {
            return nil
        }

        return QuotaSnapshot(
            primaryUsedPercent: primaryUsedPercent,
            primaryResetAt: Date(timeIntervalSince1970: primaryResetTimestamp),
            primaryWindowMinutes: primaryWindowMinutes,
            secondaryUsedPercent: secondaryUsedPercent,
            secondaryResetAt: Date(timeIntervalSince1970: secondaryResetTimestamp),
            secondaryWindowMinutes: secondaryWindowMinutes,
            contextUsedTokens: contextUsedTokens(from: info),
            contextWindowTokens: doubleValue(info?["model_context_window"]),
            capturedAt: capturedAt
        )
    }

    private static func contextUsedTokens(from info: [String: Any]?) -> Double? {
        if let lastUsage = info?["last_token_usage"] as? [String: Any],
           let tokens = doubleValue(lastUsage["input_tokens"]) {
            return tokens
        }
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
