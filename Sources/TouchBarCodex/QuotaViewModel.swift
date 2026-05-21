import Foundation

enum QuotaViewModel {
    static let waitingState = QuotaDisplayState(
        primaryRemainingPercent: 0,
        secondaryRemainingPercent: 0,
        primaryPercentText: "[--]",
        secondaryPercentText: "[--]",
        primaryColor: .gray,
        secondaryColor: .gray,
        primaryCountdownText: "--",
        secondaryCountdownText: "--",
        combinedCountdownText: "--",
        lastUpdatedAt: nil,
        availability: .waiting
    )

    static let unavailableState = QuotaDisplayState(
        primaryRemainingPercent: 0,
        secondaryRemainingPercent: 0,
        primaryPercentText: "[--]",
        secondaryPercentText: "[--]",
        primaryColor: .gray,
        secondaryColor: .gray,
        primaryCountdownText: "Unavailable",
        secondaryCountdownText: "Unavailable",
        combinedCountdownText: "Unavailable",
        lastUpdatedAt: nil,
        availability: .unavailable
    )

    static func displayState(from snapshot: QuotaSnapshot, now: Date = Date()) -> QuotaDisplayState {
        let primaryRemaining = remainingPercent(fromUsedPercent: snapshot.primaryUsedPercent)
        let secondaryRemaining = remainingPercent(fromUsedPercent: snapshot.secondaryUsedPercent)
        let primaryCountdown = countdownText(until: snapshot.primaryResetAt, now: now)
        let secondaryCountdown = countdownText(until: snapshot.secondaryResetAt, now: now)

        return QuotaDisplayState(
            primaryRemainingPercent: primaryRemaining,
            secondaryRemainingPercent: secondaryRemaining,
            primaryPercentText: percentText(forRemainingPercent: primaryRemaining),
            secondaryPercentText: percentText(forRemainingPercent: secondaryRemaining),
            primaryColor: color(forRemainingPercent: primaryRemaining),
            secondaryColor: color(forRemainingPercent: secondaryRemaining),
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

    static func percentText(forRemainingPercent remainingPercent: Double) -> String {
        "[\(Int(remainingPercent.rounded()))%]"
    }
}
