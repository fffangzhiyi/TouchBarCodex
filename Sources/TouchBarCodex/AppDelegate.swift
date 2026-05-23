@preconcurrency import AppKit
import Foundation

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private let locator = CodexSessionLocator()
    private let logReader = CodexRateLimitLogReader()
    private let reader = QuotaStreamReader()
    private let oauthReader = CodexOAuthQuotaReader()
    private let sessionMonitor = CodexSessionMonitor()
    private let touchBarController = TouchBarController()

    private var appMonitor: CodexAppMonitor?
    private var countdownTimer: Timer?
    private var pollTimer: Timer?
    private var oauthTimer: Timer?
    private var currentSession: CodexSession?
    private var lastSnapshot: QuotaSnapshot?
    private var monitoredThreadId: String?
    private var monitoredThreadEventAtMilliseconds: Int64?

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

        sessionMonitor.onThreadChanged = { [weak self] event in
            DispatchQueue.main.async {
                self?.handleThreadChange(to: event)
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
        oauthTimer?.invalidate()
        sessionMonitor.stop()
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

        if let session = locateSessionForActivation() {
            currentSession = session
            if let snapshot = QuotaFileSnapshotReader.latestSnapshot(filePath: session.rolloutFilePath) {
                handle(snapshot: snapshot)
                if lastSnapshot?.contextUsedTokens == nil,
                   let ctxSnapshot = QuotaFileSnapshotReader.latestContextSnapshot(filePath: session.rolloutFilePath) {
                    handle(snapshot: ctxSnapshot)
                }
            } else if let ctxSnapshot = QuotaFileSnapshotReader.latestContextSnapshot(filePath: session.rolloutFilePath) {
                handle(snapshot: ctxSnapshot)
            } else if let snapshot = logReader.latestSnapshot() {
                handle(snapshot: snapshot)
            } else {
                touchBarController.update(with: QuotaViewModel.waitingState)
            }
            reader.start(filePath: session.rolloutFilePath)
        } else {
            if let snapshot = logReader.latestSnapshot() {
                handle(snapshot: snapshot)
            } else {
                touchBarController.update(with: QuotaViewModel.waitingState)
            }
        }

        startTimers()
        sessionMonitor.start()
        refreshFromOAuth()
    }

    private func deactivateForCodex() {
        touchBarController.hide()
        countdownTimer?.invalidate()
        pollTimer?.invalidate()
        oauthTimer?.invalidate()
        countdownTimer = nil
        pollTimer = nil
        oauthTimer = nil
        reader.stop()
        sessionMonitor.stop()
        monitoredThreadId = nil
        monitoredThreadEventAtMilliseconds = nil
        currentSession = nil
    }

    private func pollRefresh() {
        guard let session = locator.locateActiveSession() else {
            if lastSnapshot == nil {
                if let snapshot = logReader.latestSnapshot() {
                    handle(snapshot: snapshot)
                } else {
                    touchBarController.update(with: QuotaViewModel.waitingState)
                }
            }
            return
        }

        if session != currentSession {
            if let monitoredId = monitoredThreadId,
               monitoredId == currentSession?.threadId,
               session.threadId != monitoredId,
               monitoredThreadEventAtMilliseconds.map({ session.updatedAtMilliseconds <= $0 }) ?? true {
                return
            }
            monitoredThreadId = nil
            monitoredThreadEventAtMilliseconds = nil
            currentSession = session
            clearContextForSessionChange()
            reader.start(filePath: session.rolloutFilePath)
            if let snapshot = QuotaFileSnapshotReader.latestSnapshot(filePath: session.rolloutFilePath) {
                handle(snapshot: snapshot)
                if lastSnapshot?.contextUsedTokens == nil,
                   let ctxSnapshot = QuotaFileSnapshotReader.latestContextSnapshot(filePath: session.rolloutFilePath) {
                    handle(snapshot: ctxSnapshot)
                }
            } else if let ctxSnapshot = QuotaFileSnapshotReader.latestContextSnapshot(filePath: session.rolloutFilePath) {
                handle(snapshot: ctxSnapshot)
            }
            return
        }

        if let snapshot = QuotaFileSnapshotReader.latestSnapshot(filePath: session.rolloutFilePath) {
            handle(snapshot: snapshot)
            if lastSnapshot?.contextUsedTokens == nil,
               let ctxSnapshot = QuotaFileSnapshotReader.latestContextSnapshot(filePath: session.rolloutFilePath) {
                handle(snapshot: ctxSnapshot)
            }
        } else if let ctxSnapshot = QuotaFileSnapshotReader.latestContextSnapshot(filePath: session.rolloutFilePath) {
            handle(snapshot: ctxSnapshot)
        } else if lastSnapshot == nil, let snapshot = logReader.latestSnapshot() {
            handle(snapshot: snapshot)
        }

        reader.rereadTail(filePath: session.rolloutFilePath)
    }

    private func refreshFromOAuth() {
        Task { @MainActor in
            guard let snapshot = await oauthReader.fetchSnapshot() else {
                return
            }
            let merged = merge(snapshot: snapshot, into: lastSnapshot)
            lastSnapshot = merged
            touchBarController.update(with: QuotaViewModel.displayState(from: merged))
        }
    }

    private func handleThreadChange(to event: CodexSessionMonitor.ThreadEvent) {
        guard let session = locator.locate(byThreadId: event.threadId),
              session != currentSession else {
            return
        }

        monitoredThreadId = event.threadId
        monitoredThreadEventAtMilliseconds = event.timestampMilliseconds
        currentSession = session
        clearContextForSessionChange()
        reader.start(filePath: session.rolloutFilePath)

        if let snapshot = QuotaFileSnapshotReader.latestSnapshot(filePath: session.rolloutFilePath) {
            handle(snapshot: snapshot)
            if lastSnapshot?.contextUsedTokens == nil,
               let ctxSnapshot = QuotaFileSnapshotReader.latestContextSnapshot(filePath: session.rolloutFilePath) {
                handle(snapshot: ctxSnapshot)
            }
        } else if let ctxSnapshot = QuotaFileSnapshotReader.latestContextSnapshot(filePath: session.rolloutFilePath) {
            handle(snapshot: ctxSnapshot)
        }
    }

    private func locateSessionForActivation() -> CodexSession? {
        let stateSession = locator.locateActiveSession()

        guard let resumedEvent = sessionMonitor.latestResumedThreadEvent(),
              let resumedSession = locator.locate(byThreadId: resumedEvent.threadId) else {
            return stateSession
        }

        guard let stateSession else {
            return resumedSession
        }

        if resumedEvent.timestampMilliseconds >= stateSession.updatedAtMilliseconds {
            monitoredThreadId = resumedEvent.threadId
            monitoredThreadEventAtMilliseconds = resumedEvent.timestampMilliseconds
            return resumedSession
        }

        return stateSession
    }

    private func startTimers() {
        countdownTimer?.invalidate()
        pollTimer?.invalidate()

        countdownTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshCountdown()
            }
        }

        pollTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollRefresh()
            }
        }

        oauthTimer?.invalidate()
        oauthTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshFromOAuth()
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
            primaryWindowMinutes: previousSnapshot.primaryWindowMinutes,
            secondaryUsedPercent: previousSnapshot.secondaryUsedPercent,
            secondaryResetAt: previousSnapshot.secondaryResetAt,
            secondaryWindowMinutes: previousSnapshot.secondaryWindowMinutes,
            contextUsedTokens: previousSnapshot.contextUsedTokens ?? snapshot.contextUsedTokens,
            contextWindowTokens: previousSnapshot.contextWindowTokens ?? snapshot.contextWindowTokens,
            capturedAt: previousSnapshot.capturedAt
        )
    }

    private func merge(snapshot: QuotaSnapshot, into previousSnapshot: QuotaSnapshot?) -> QuotaSnapshot {
        guard let previousSnapshot else {
            return snapshot
        }

        let isContextOnly = snapshot.isContextOnly
        return QuotaSnapshot(
            primaryUsedPercent: isContextOnly ? previousSnapshot.primaryUsedPercent : snapshot.primaryUsedPercent,
            primaryResetAt: isContextOnly ? previousSnapshot.primaryResetAt : snapshot.primaryResetAt,
            primaryWindowMinutes: isContextOnly ? previousSnapshot.primaryWindowMinutes : snapshot.primaryWindowMinutes,
            secondaryUsedPercent: isContextOnly ? previousSnapshot.secondaryUsedPercent : snapshot.secondaryUsedPercent,
            secondaryResetAt: isContextOnly ? previousSnapshot.secondaryResetAt : snapshot.secondaryResetAt,
            secondaryWindowMinutes: isContextOnly ? previousSnapshot.secondaryWindowMinutes : snapshot.secondaryWindowMinutes,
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
