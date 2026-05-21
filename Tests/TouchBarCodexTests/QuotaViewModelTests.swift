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
        capturedAt: now
    )

    let state = QuotaViewModel.displayState(from: snapshot, now: now)

    #expect(state.availability == .available)
    #expect(state.primaryRemainingPercent == 85)
    #expect(state.secondaryRemainingPercent == 55)
    #expect(state.primaryPercentText == "[85%]")
    #expect(state.secondaryPercentText == "[55%]")
    #expect(state.primaryColor == .green)
    #expect(state.secondaryColor == .yellow)
    #expect(state.combinedCountdownText == "2h 12m · 6d 7h")
}

@Test func usesRedWhenRemainingIsBelowTwentyPercent() {
    let now = Date(timeIntervalSince1970: 1_000)
    let snapshot = QuotaSnapshot(
        primaryUsedPercent: 85,
        primaryResetAt: Date(timeIntervalSince1970: 2_000),
        secondaryUsedPercent: 80,
        secondaryResetAt: Date(timeIntervalSince1970: 2_000),
        capturedAt: now
    )

    let state = QuotaViewModel.displayState(from: snapshot, now: now)

    #expect(state.primaryRemainingPercent == 15)
    #expect(state.secondaryRemainingPercent == 20)
    #expect(state.primaryColor == .red)
    #expect(state.secondaryColor == .yellow)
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
    #expect(QuotaViewModel.waitingState.availability == .waiting)
    #expect(QuotaViewModel.unavailableState.combinedCountdownText == "Unavailable")
    #expect(QuotaViewModel.unavailableState.primaryPercentText == "[--]")
    #expect(QuotaViewModel.unavailableState.availability == .unavailable)
}
