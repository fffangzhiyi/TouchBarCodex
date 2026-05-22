import Foundation

struct QuotaSnapshot: Equatable {
    let primaryUsedPercent: Double
    let primaryResetAt: Date
    let secondaryUsedPercent: Double
    let secondaryResetAt: Date
    let contextUsedTokens: Double?
    let contextWindowTokens: Double?
    let capturedAt: Date

    func clearingContext() -> QuotaSnapshot {
        QuotaSnapshot(
            primaryUsedPercent: primaryUsedPercent,
            primaryResetAt: primaryResetAt,
            secondaryUsedPercent: secondaryUsedPercent,
            secondaryResetAt: secondaryResetAt,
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
