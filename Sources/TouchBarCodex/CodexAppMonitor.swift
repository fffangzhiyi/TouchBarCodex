@preconcurrency import AppKit
import Foundation

@MainActor
final class CodexAppMonitor {
    private let workspace: NSWorkspace
    private var observer: Any?
    private let onChange: (Bool) -> Void

    private(set) var isCodexActive = false

    init(workspace: NSWorkspace = .shared, onChange: @escaping (Bool) -> Void) {
        self.workspace = workspace
        self.onChange = onChange
    }

    func start() {
        observer = workspace.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            Task { @MainActor in
                self.update(activeApplication: app)
            }
        }

        update(activeApplication: workspace.frontmostApplication)
    }

    func stop() {
        if let observer {
            workspace.notificationCenter.removeObserver(observer)
            self.observer = nil
        }
    }

    private func update(activeApplication: NSRunningApplication?) {
        let nextValue = activeApplication.map(isCodexApplication) ?? false
        guard nextValue != isCodexActive else {
            return
        }

        isCodexActive = nextValue
        onChange(nextValue)
    }

    private func isCodexApplication(_ application: NSRunningApplication) -> Bool {
        let bundleIdentifier = application.bundleIdentifier?.lowercased() ?? ""
        let localizedName = application.localizedName?.lowercased() ?? ""

        return bundleIdentifier.contains("codex") || localizedName.contains("codex")
    }
}
