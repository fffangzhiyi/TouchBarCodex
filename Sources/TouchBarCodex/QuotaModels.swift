import Foundation

struct QuotaSnapshot: Equatable {
    let primaryUsedPercent: Double
    let primaryResetAt: Date
    let primaryWindowMinutes: Int
    let secondaryUsedPercent: Double
    let secondaryResetAt: Date
    let secondaryWindowMinutes: Int
    let contextUsedTokens: Double?
    let contextWindowTokens: Double?
    let capturedAt: Date

    static let contextOnlySentinel = QuotaSnapshot(
        primaryUsedPercent: 0,
        primaryResetAt: Date.distantFuture,
        primaryWindowMinutes: 0,
        secondaryUsedPercent: 0,
        secondaryResetAt: Date.distantFuture,
        secondaryWindowMinutes: 0,
        contextUsedTokens: nil,
        contextWindowTokens: nil,
        capturedAt: Date.distantPast
    )

    var isContextOnly: Bool {
        primaryResetAt == Date.distantFuture && secondaryResetAt == Date.distantFuture
    }

    func clearingContext() -> QuotaSnapshot {
        QuotaSnapshot(
            primaryUsedPercent: primaryUsedPercent,
            primaryResetAt: primaryResetAt,
            primaryWindowMinutes: primaryWindowMinutes,
            secondaryUsedPercent: secondaryUsedPercent,
            secondaryResetAt: secondaryResetAt,
            secondaryWindowMinutes: secondaryWindowMinutes,
            contextUsedTokens: nil,
            contextWindowTokens: nil,
            capturedAt: capturedAt
        )
    }
}

enum QuotaColor: Equatable {
    case green
    case yellow
    case red
    case gray
}

enum QuotaAvailability: Equatable {
    case available
    case waiting
    case unavailable
}

struct QuotaDisplayState: Equatable {
    let primaryRemainingPercent: Double
    let secondaryRemainingPercent: Double
    let contextRemainingPercent: Double
    let primaryPercentText: String
    let secondaryPercentText: String
    let contextPercentText: String
    let primaryColor: QuotaColor
    let secondaryColor: QuotaColor
    let contextColor: QuotaColor
    let primaryCountdownText: String
    let secondaryCountdownText: String
    let combinedCountdownText: String
    let lastUpdatedAt: Date?
    let availability: QuotaAvailability
}

struct SegmentedProgress {
    static func fractions(for percent: Double, segments: Int) -> [Double] {
        guard segments > 0 else { return [] }

        let clampedPercent = max(0, min(100, percent))
        let filledSegments = clampedPercent / 100 * Double(segments)

        return (0..<segments).map { index in
            max(0, min(1, filledSegments - Double(index)))
        }
    }
}
