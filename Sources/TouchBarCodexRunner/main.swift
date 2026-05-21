@preconcurrency import AppKit
import TouchBarCodex

@MainActor
@main
struct TouchBarCodexRunner {
    private static var retainedDelegate: AppDelegate?

    static func main() {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        retainedDelegate = delegate
        application.delegate = delegate
        application.run()
    }
}
