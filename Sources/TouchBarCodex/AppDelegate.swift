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
                self?.touchBarController.update(with: QuotaViewModel.unavailableState)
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
            touchBarController.update(with: QuotaViewModel.waitingState)
            return
        }

        if session != currentSession {
            currentSession = session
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
            return
        }

        lastSnapshot = snapshot
        touchBarController.update(with: QuotaViewModel.displayState(from: snapshot))
    }

    private func refreshCountdown() {
        guard let lastSnapshot else {
            touchBarController.update(with: QuotaViewModel.waitingState)
            return
        }

        touchBarController.update(with: QuotaViewModel.displayState(from: lastSnapshot))
    }
}
