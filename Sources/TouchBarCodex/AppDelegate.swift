@preconcurrency import AppKit
import Foundation

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private let locator = CodexSessionLocator()
    private let reader = QuotaStreamReader()
    private let touchBarController = TouchBarController()

    private var appMonitor: CodexAppMonitor?
    private var countdownTimer: Timer?
    private var fallbackTimer: Timer?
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
        fallbackTimer?.invalidate()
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
        refreshSession()
    }

    private func deactivateForCodex() {
        touchBarController.hide()
        countdownTimer?.invalidate()
        fallbackTimer?.invalidate()
        countdownTimer = nil
        fallbackTimer = nil
        reader.stop()
        currentSession = nil
    }

    private func refreshSession() {
        guard let session = locator.locateActiveSession() else {
            currentSession = nil
            reader.stop()
            touchBarController.update(with: QuotaViewModel.waitingState)
            return
        }

        guard session != currentSession else {
            return
        }

        currentSession = session
        reader.start(filePath: session.rolloutFilePath)
    }

    private func startTimers() {
        countdownTimer?.invalidate()
        fallbackTimer?.invalidate()

        countdownTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshCountdown()
            }
        }

        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshSession()
                if let path = self?.currentSession?.rolloutFilePath {
                    self?.reader.rereadTail(filePath: path)
                }
            }
        }
    }

    private func handle(snapshot: QuotaSnapshot) {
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
