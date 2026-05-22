import Foundation
import Testing
@testable import TouchBarCodex

@Test func buildsRemainingPercentagesColorsAndCountdowns() {
    let now = Date(timeIntervalSince1970: 1_000)
    let snapshot = QuotaSnapshot(
        primaryUsedPercent: 15,
        primaryResetAt: Date(timeIntervalSince1970: 1_000 + 2 * 60 * 60 + 12 * 60),
        primaryWindowMinutes: 300,
        secondaryUsedPercent: 45,
        secondaryResetAt: Date(timeIntervalSince1970: 1_000 + 6 * 24 * 60 * 60 + 7 * 60 * 60),
        secondaryWindowMinutes: 10080,
        contextUsedTokens: 64_600,
        contextWindowTokens: 258_400,
        capturedAt: now
    )

    let state = QuotaViewModel.displayState(from: snapshot, now: now)

    #expect(state.availability == .available)
    #expect(state.primaryRemainingPercent == 85)
    #expect(state.secondaryRemainingPercent == 55)
    #expect(state.contextRemainingPercent == 75)
    #expect(state.primaryPercentText == "[85%]")
    #expect(state.secondaryPercentText == "[55%]")
    #expect(state.contextPercentText == "[75%]")
    #expect(state.primaryColor == .green)
    #expect(state.secondaryColor == .yellow)
    #expect(state.contextColor == .green)
    #expect(state.combinedCountdownText == "2h 12m · 6d 7h")
}

@Test func usesRedWhenRemainingIsBelowTwentyPercent() {
    let now = Date(timeIntervalSince1970: 1_000)
    let snapshot = QuotaSnapshot(
        primaryUsedPercent: 85,
        primaryResetAt: Date(timeIntervalSince1970: 2_000),
        primaryWindowMinutes: 300,
        secondaryUsedPercent: 80,
        secondaryResetAt: Date(timeIntervalSince1970: 2_000),
        secondaryWindowMinutes: 10080,
        contextUsedTokens: 232_560,
        contextWindowTokens: 258_400,
        capturedAt: now
    )

    let state = QuotaViewModel.displayState(from: snapshot, now: now)

    #expect(state.primaryRemainingPercent == 15)
    #expect(state.secondaryRemainingPercent == 20)
    #expect(state.contextRemainingPercent == 10)
    #expect(state.primaryColor == .red)
    #expect(state.secondaryColor == .yellow)
    #expect(state.contextColor == .red)
}

@Test func continuousTenSegmentFillFractionsDoNotJumpByWholeBlocks() {
    let fractions = SegmentedProgress.fractions(for: 85, segments: 10)

    #expect(Array(fractions.prefix(8)) == Array(repeating: 1.0, count: 8))
    #expect(fractions[8] == 0.5)
    #expect(fractions[9] == 0.0)
}

@Test func waitingAndUnavailableStatesUseSpecifiedText() {
    #expect(QuotaViewModel.waitingState.combinedCountdownText == "--")
    #expect(QuotaViewModel.waitingState.primaryPercentText == "[--]")
    #expect(QuotaViewModel.waitingState.contextPercentText == "[--]")
    #expect(QuotaViewModel.waitingState.availability == .waiting)
    #expect(QuotaViewModel.unavailableState.combinedCountdownText == "Unavailable")
    #expect(QuotaViewModel.unavailableState.primaryPercentText == "[--]")
    #expect(QuotaViewModel.unavailableState.contextPercentText == "[--]")
    #expect(QuotaViewModel.unavailableState.availability == .unavailable)
}

@Test func clearingContextPreservesGlobalQuotaData() {
    let snapshot = QuotaSnapshot(
        primaryUsedPercent: 25,
        primaryResetAt: Date(timeIntervalSince1970: 2_000),
        primaryWindowMinutes: 300,
        secondaryUsedPercent: 40,
        secondaryResetAt: Date(timeIntervalSince1970: 3_000),
        secondaryWindowMinutes: 10080,
        contextUsedTokens: 100_000,
        contextWindowTokens: 200_000,
        capturedAt: Date(timeIntervalSince1970: 1_000)
    )

    let cleared = snapshot.clearingContext()

    #expect(cleared.primaryUsedPercent == snapshot.primaryUsedPercent)
    #expect(cleared.primaryResetAt == snapshot.primaryResetAt)
    #expect(cleared.primaryWindowMinutes == snapshot.primaryWindowMinutes)
    #expect(cleared.secondaryUsedPercent == snapshot.secondaryUsedPercent)
    #expect(cleared.secondaryResetAt == snapshot.secondaryResetAt)
    #expect(cleared.secondaryWindowMinutes == snapshot.secondaryWindowMinutes)
    #expect(cleared.contextUsedTokens == nil)
    #expect(cleared.contextWindowTokens == nil)
    #expect(cleared.capturedAt == snapshot.capturedAt)
}

@Test func detectsPrimaryQuotaReset() {
    let snapshot = QuotaSnapshot(
        primaryUsedPercent: 80,
        primaryResetAt: Date(timeIntervalSince1970: 1_000),
        primaryWindowMinutes: 300,
        secondaryUsedPercent: 50,
        secondaryResetAt: Date(timeIntervalSince1970: 2_000),
        secondaryWindowMinutes: 10080,
        contextUsedTokens: nil,
        contextWindowTokens: nil,
        capturedAt: Date(timeIntervalSince1970: 500)
    )
    let now = Date(timeIntervalSince1970: 1_500)

    let state = QuotaViewModel.displayState(from: snapshot, now: now)

    #expect(state.primaryRemainingPercent == 100)
    #expect(state.secondaryRemainingPercent == 50)
    #expect(state.primaryPercentText == "[100%]")
    #expect(state.primaryColor == .green)
}

@Test func detectsBothQuotaResets() {
    let snapshot = QuotaSnapshot(
        primaryUsedPercent: 80,
        primaryResetAt: Date(timeIntervalSince1970: 1_000),
        primaryWindowMinutes: 300,
        secondaryUsedPercent: 50,
        secondaryResetAt: Date(timeIntervalSince1970: 2_000),
        secondaryWindowMinutes: 10080,
        contextUsedTokens: nil,
        contextWindowTokens: nil,
        capturedAt: Date(timeIntervalSince1970: 500)
    )
    let now = Date(timeIntervalSince1970: 3_000)

    let state = QuotaViewModel.displayState(from: snapshot, now: now)

    #expect(state.primaryRemainingPercent == 100)
    #expect(state.secondaryRemainingPercent == 100)
}

@Test func noFalseResetWhenWithinWindow() {
    let snapshot = QuotaSnapshot(
        primaryUsedPercent: 30,
        primaryResetAt: Date(timeIntervalSince1970: 2_000),
        primaryWindowMinutes: 300,
        secondaryUsedPercent: 40,
        secondaryResetAt: Date(timeIntervalSince1970: 3_000),
        secondaryWindowMinutes: 10080,
        contextUsedTokens: nil,
        contextWindowTokens: nil,
        capturedAt: Date(timeIntervalSince1970: 500)
    )
    let now = Date(timeIntervalSince1970: 1_500)

    let state = QuotaViewModel.displayState(from: snapshot, now: now)

    #expect(state.primaryRemainingPercent == 70)
    #expect(state.secondaryRemainingPercent == 60)
}

@Test func nextResetAdvancesPastCurrentTime() {
    let resetAt = Date(timeIntervalSince1970: 1_000)
    let now = Date(timeIntervalSince1970: 3_000)

    let next = QuotaViewModel.nextReset(after: resetAt, windowMinutes: 300, now: now)

    #expect(next > now)
    #expect(next.timeIntervalSince(resetAt).truncatingRemainder(dividingBy: 300 * 60) == 0)
}
