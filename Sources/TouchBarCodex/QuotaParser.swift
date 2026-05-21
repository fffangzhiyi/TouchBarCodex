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
              let rateLimits = payload["rate_limits"] as? [String: Any],
              let primary = rateLimits["primary"] as? [String: Any],
              let secondary = rateLimits["secondary"] as? [String: Any],
              let primaryUsedPercent = primary["used_percent"] as? Double,
              let secondaryUsedPercent = secondary["used_percent"] as? Double,
              let primaryWindowMinutes = primary["window_minutes"] as? Int,
              let secondaryWindowMinutes = secondary["window_minutes"] as? Int,
              primaryWindowMinutes == 300,
              secondaryWindowMinutes == 10080,
              let primaryResetTimestamp = primary["resets_at"] as? TimeInterval,
              let secondaryResetTimestamp = secondary["resets_at"] as? TimeInterval else {
            return nil
        }

        return QuotaSnapshot(
            primaryUsedPercent: primaryUsedPercent,
            primaryResetAt: Date(timeIntervalSince1970: primaryResetTimestamp),
            secondaryUsedPercent: secondaryUsedPercent,
            secondaryResetAt: Date(timeIntervalSince1970: secondaryResetTimestamp),
            capturedAt: capturedAt
        )
    }
}
