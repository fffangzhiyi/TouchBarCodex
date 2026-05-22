import Foundation
import Testing
@testable import TouchBarCodex

@Test func buildsRemainingPercentagesColorsAndCountdowns() {
    let now = Date(timeIntervalSince1970: 1_000)
    let snapshot = QuotaSnapshot(
        primaryUsedPercent: 15,
        primaryResetAt: Date(timeIntervalSince1970: 1_000 + 2 * 60 * 60 + 12 * 60),
        secondaryUsedPercent: 45,
        secondaryResetAt: Date(timeIntervalSince1970: 1_000 + 6 * 24 * 60 * 60 + 7 * 60 * 60),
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
        secondaryUsedPercent: 80,
        secondaryResetAt: Date(timeIntervalSince1970: 2_000),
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
        secondaryUsedPercent: 40,
        secondaryResetAt: Date(timeIntervalSince1970: 3_000),
        contextUsedTokens: 100_000,
        contextWindowTokens: 200_000,
        capturedAt: Date(timeIntervalSince1970: 1_000)
    )

    let cleared = snapshot.clearingContext()

    #expect(cleared.primaryUsedPercent == snapshot.primaryUsedPercent)
    #expect(cleared.primaryResetAt == snapshot.primaryResetAt)
    #expect(cleared.secondaryUsedPercent == snapshot.secondaryUsedPercent)
    #expect(cleared.secondaryResetAt == snapshot.secondaryResetAt)
    #expect(cleared.contextUsedTokens == nil)
    #expect(cleared.contextWindowTokens == nil)
    #expect(cleared.capturedAt == snapshot.capturedAt)
}
