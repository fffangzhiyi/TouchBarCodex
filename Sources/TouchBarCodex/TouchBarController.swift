@preconcurrency import AppKit

@MainActor
final class TouchBarController: NSObject, NSTouchBarDelegate {
    private static let quotaItemIdentifier = NSTouchBarItem.Identifier("com.boen.touchbarcodex.quota")

    private let touchBar = NSTouchBar()
    private let quotaView = QuotaTouchBarView()
    private let privateSupport = PrivateTouchBarSupport()
    private var isVisible = false

    override init() {
        super.init()
        touchBar.delegate = self
        touchBar.defaultItemIdentifiers = [Self.quotaItemIdentifier]
    }

    func show() {
        guard !isVisible else {
            return
        }

        privateSupport.showSystemModalTouchBar(touchBar)
        isVisible = true
    }

    func hide() {
        guard isVisible else {
            return
        }

        privateSupport.hideSystemModalTouchBar(touchBar)
        isVisible = false
    }

    func update(with state: QuotaDisplayState) {
        quotaView.update(with: state)
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        guard identifier == Self.quotaItemIdentifier else {
            return nil
        }

        let item = NSCustomTouchBarItem(identifier: identifier)
        item.view = quotaView
        item.visibilityPriority = .high
        return item
    }
}
