@preconcurrency import AppKit
import Foundation

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private let locator = CodexSessionLocator()
    private let logReader = CodexRateLimitLogReader()
    private let reader = QuotaStreamReader()
    private let touchBarController = TouchBarController()

    private var appMonitor: CodexAppMonitor?
    private var countdownTimer: Timer?
    private var pollTimer: Timer?
    private var currentSession: CodexSession?
    private var lastSnapshot: QuotaSnapshot?

    public override init() {
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        reader.onSnapshot = { [weak self] snapshot in
            DispatchQueue.main.async {
                self?.handle(snapshot: snapshot)
            }
        }

        reader.onUnavailable = { [weak self] in
            DispatchQueue.main.async {
                self?.handleReaderUnavailable()
            }
        }

        let monitor = CodexAppMonitor { [weak self] isActive in
            self?.handleCodexActivationChanged(isActive)
        }
        appMonitor = monitor
        monitor.start()
    }

    public func applicationWillTerminate(_ notification: Notification) {
        countdownTimer?.invalidate()
        pollTimer?.invalidate()
        appMonitor?.stop()
        reader.stop()
    }

    private func handleCodexActivationChanged(_ isActive: Bool) {
        if isActive {
            activateForCodex()
        } else {
            deactivateForCodex()
        }
    }

    private func activateForCodex() {
        touchBarController.show()
        touchBarController.update(with: lastSnapshot.map { QuotaViewModel.displayState(from: $0) } ?? QuotaViewModel.waitingState)
        startTimers()
        refreshQuotaData()
    }

    private func deactivateForCodex() {
        touchBarController.hide()
        countdownTimer?.invalidate()
        pollTimer?.invalidate()
        countdownTimer = nil
        pollTimer = nil
        reader.stop()
        currentSession = nil
        clearStoredContext(updateTouchBar: false)
    }

    private func refreshQuotaData() {
        if let snapshot = logReader.latestSnapshot() {
            handle(snapshot: snapshot)
        }

        refreshSession()
    }

    private func refreshSession() {
        guard let session = locator.locateActiveSession() else {
            currentSession = nil
            reader.stop()
            clearStoredContext(updateTouchBar: false)
            touchBarController.update(with: QuotaViewModel.waitingState)
            return
        }

        if session != currentSession {
            currentSession = session
            clearContextForSessionChange()
            reader.start(filePath: session.rolloutFilePath)
            return
        }

        reader.rereadTail(filePath: session.rolloutFilePath)
    }

    private func startTimers() {
        countdownTimer?.invalidate()
        pollTimer?.invalidate()

        countdownTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshCountdown()
            }
        }

        pollTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshQuotaData()
            }
        }
    }

    private func handle(snapshot: QuotaSnapshot) {
        if let lastSnapshot, snapshot.capturedAt < lastSnapshot.capturedAt {
            let mergedSnapshot = mergeContextIfNeeded(from: snapshot, into: lastSnapshot)
            self.lastSnapshot = mergedSnapshot
            touchBarController.update(with: QuotaViewModel.displayState(from: mergedSnapshot))
            return
        }

        let mergedSnapshot = merge(snapshot: snapshot, into: lastSnapshot)
        lastSnapshot = mergedSnapshot
        touchBarController.update(with: QuotaViewModel.displayState(from: mergedSnapshot))
    }

    private func mergeContextIfNeeded(from snapshot: QuotaSnapshot, into previousSnapshot: QuotaSnapshot) -> QuotaSnapshot {
        guard previousSnapshot.contextUsedTokens == nil || previousSnapshot.contextWindowTokens == nil else {
            return previousSnapshot
        }

        return QuotaSnapshot(
            primaryUsedPercent: previousSnapshot.primaryUsedPercent,
            primaryResetAt: previousSnapshot.primaryResetAt,
            secondaryUsedPercent: previousSnapshot.secondaryUsedPercent,
            secondaryResetAt: previousSnapshot.secondaryResetAt,
            contextUsedTokens: previousSnapshot.contextUsedTokens ?? snapshot.contextUsedTokens,
            contextWindowTokens: previousSnapshot.contextWindowTokens ?? snapshot.contextWindowTokens,
            capturedAt: previousSnapshot.capturedAt
        )
    }

    private func merge(snapshot: QuotaSnapshot, into previousSnapshot: QuotaSnapshot?) -> QuotaSnapshot {
        guard let previousSnapshot else {
            return snapshot
        }

        return QuotaSnapshot(
            primaryUsedPercent: snapshot.primaryUsedPercent,
            primaryResetAt: snapshot.primaryResetAt,
            secondaryUsedPercent: snapshot.secondaryUsedPercent,
            secondaryResetAt: snapshot.secondaryResetAt,
            contextUsedTokens: snapshot.contextUsedTokens ?? previousSnapshot.contextUsedTokens,
            contextWindowTokens: snapshot.contextWindowTokens ?? previousSnapshot.contextWindowTokens,
            capturedAt: snapshot.capturedAt
        )
    }

    private func clearContextForSessionChange() {
        clearStoredContext(updateTouchBar: true)
    }

    private func clearStoredContext(updateTouchBar: Bool) {
        guard let lastSnapshot else {
            if updateTouchBar {
                touchBarController.update(with: QuotaViewModel.waitingState)
            }
            return
        }

        let clearedSnapshot = lastSnapshot.clearingContext()
        self.lastSnapshot = clearedSnapshot
        if updateTouchBar {
            touchBarController.update(with: QuotaViewModel.displayState(from: clearedSnapshot))
        }
    }

    private func handleReaderUnavailable() {
        guard lastSnapshot == nil else {
            return
        }

        touchBarController.update(with: QuotaViewModel.unavailableState)
    }

    private func refreshCountdown() {
        guard let lastSnapshot else {
            touchBarController.update(with: QuotaViewModel.waitingState)
            return
        }

        touchBarController.update(with: QuotaViewModel.displayState(from: lastSnapshot))
    }
}
