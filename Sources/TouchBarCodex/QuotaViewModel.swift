import Foundation

enum QuotaViewModel {
    static let waitingState = QuotaDisplayState(
        primaryRemainingPercent: 0,
        secondaryRemainingPercent: 0,
        contextRemainingPercent: 0,
        primaryPercentText: "[--]",
        secondaryPercentText: "[--]",
        contextPercentText: "[--]",
        primaryColor: .gray,
        secondaryColor: .gray,
        contextColor: .gray,
        primaryCountdownText: "--",
        secondaryCountdownText: "--",
        combinedCountdownText: "--",
        lastUpdatedAt: nil,
        availability: .waiting
    )

    static let unavailableState = QuotaDisplayState(
        primaryRemainingPercent: 0,
        secondaryRemainingPercent: 0,
        contextRemainingPercent: 0,
        primaryPercentText: "[--]",
        secondaryPercentText: "[--]",
        contextPercentText: "[--]",
        primaryColor: .gray,
        secondaryColor: .gray,
        contextColor: .gray,
        primaryCountdownText: "Unavailable",
        secondaryCountdownText: "Unavailable",
        combinedCountdownText: "Unavailable",
        lastUpdatedAt: nil,
        availability: .unavailable
    )

    static func displayState(from snapshot: QuotaSnapshot, now: Date = Date()) -> QuotaDisplayState {
        let effectivePrimaryUsed = now >= snapshot.primaryResetAt ? 0.0 : snapshot.primaryUsedPercent
        let effectiveSecondaryUsed = now >= snapshot.secondaryResetAt ? 0.0 : snapshot.secondaryUsedPercent
        let primaryRemaining = remainingPercent(fromUsedPercent: effectivePrimaryUsed)
        let secondaryRemaining = remainingPercent(fromUsedPercent: effectiveSecondaryUsed)
        let contextRemaining = contextRemainingPercent(
            usedTokens: snapshot.contextUsedTokens,
            windowTokens: snapshot.contextWindowTokens
        )
        let primaryCountdown = countdownText(until: nextReset(after: snapshot.primaryResetAt, windowMinutes: snapshot.primaryWindowMinutes, now: now), now: now)
        let secondaryCountdown = countdownText(until: nextReset(after: snapshot.secondaryResetAt, windowMinutes: snapshot.secondaryWindowMinutes, now: now), now: now)

        return QuotaDisplayState(
            primaryRemainingPercent: primaryRemaining,
            secondaryRemainingPercent: secondaryRemaining,
            contextRemainingPercent: contextRemaining ?? 0,
            primaryPercentText: percentText(forRemainingPercent: primaryRemaining),
            secondaryPercentText: percentText(forRemainingPercent: secondaryRemaining),
            contextPercentText: contextRemaining.map(percentText(forRemainingPercent:)) ?? "[--]",
            primaryColor: color(forRemainingPercent: primaryRemaining),
            secondaryColor: color(forRemainingPercent: secondaryRemaining),
            contextColor: contextRemaining.map(color(forRemainingPercent:)) ?? .gray,
            primaryCountdownText: primaryCountdown,
            secondaryCountdownText: secondaryCountdown,
            combinedCountdownText: "\(primaryCountdown) · \(secondaryCountdown)",
            lastUpdatedAt: snapshot.capturedAt,
            availability: .available
        )
    }

    static func remainingPercent(fromUsedPercent usedPercent: Double) -> Double {
        max(0, min(100, 100 - usedPercent))
    }

    static func contextRemainingPercent(usedTokens: Double?, windowTokens: Double?) -> Double? {
        guard let usedTokens, let windowTokens, windowTokens > 0 else {
            return nil
        }

        return max(0, min(100, 100 - usedTokens / windowTokens * 100))
    }

    static func color(forRemainingPercent remainingPercent: Double) -> QuotaColor {
        if remainingPercent > 60 {
            return .green
        }

        if remainingPercent >= 20 {
            return .yellow
        }

        return .red
    }

    static func countdownText(until resetAt: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(resetAt.timeIntervalSince(now)))
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60

        if days > 0 {
            return "\(days)d \(hours)h"
        }

        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }

        return "\(minutes)m"
    }

    static func nextReset(after resetAt: Date, windowMinutes: Int, now: Date) -> Date {
        guard windowMinutes > 0 else {
            return resetAt
        }

        var next = resetAt
        while next <= now {
            next = next.addingTimeInterval(TimeInterval(windowMinutes * 60))
        }
        return next
    }

    static func percentText(forRemainingPercent remainingPercent: Double) -> String {
        "[\(Int(remainingPercent.rounded()))%]"
    }
}
