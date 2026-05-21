@preconcurrency import AppKit
import Darwin
import ObjectiveC.runtime

@MainActor
final class PrivateTouchBarSupport {
    private static let trayIdentifier = NSTouchBarItem.Identifier("com.boen.touchbarcodex.tray")

    private let dfrHandle: UnsafeMutableRawPointer?
    private var trayItem: NSCustomTouchBarItem?
    private var isSystemModalPresented = false

    init() {
        dfrHandle = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_NOW)
    }

    func showSystemModalTouchBar(_ touchBar: NSTouchBar) {
        ensureTrayItem()
        setControlStripPresence(true)
        setCloseBoxShownWhenFrontMost(false)
        presentSystemModal(touchBar)
    }

    func hideSystemModalTouchBar(_ touchBar: NSTouchBar) {
        dismissSystemModal(touchBar)
        setControlStripPresence(false)
    }

    private func ensureTrayItem() {
        guard trayItem == nil else {
            return
        }

        let item = NSCustomTouchBarItem(identifier: Self.trayIdentifier)
        let button = NSButton(title: "Codex", target: nil, action: nil)
        button.bezelColor = .clear
        button.isBordered = false
        item.view = button
        trayItem = item

        let selector = NSSelectorFromString("addSystemTrayItem:")
        invokeClassMethod(
            on: NSCustomTouchBarItem.self,
            selector: selector,
            argument: item
        )
    }

    private func presentSystemModal(_ touchBar: NSTouchBar) {
        guard !isSystemModalPresented else {
            return
        }

        if invokeTouchBarClassMethod(
            selectorName: "presentSystemModalTouchBar:systemTrayItemIdentifier:",
            touchBar: touchBar
        ) || invokeTouchBarClassMethod(
            selectorName: "presentSystemModalFunctionBar:systemTrayItemIdentifier:",
            touchBar: touchBar
        ) {
            isSystemModalPresented = true
            return
        }

        // Fallback for systems where only the public responder-chain path works.
        NSApp.touchBar = touchBar
        isSystemModalPresented = true
    }

    private func dismissSystemModal(_ touchBar: NSTouchBar) {
        if isSystemModalPresented {
            _ = invokeTouchBarDismiss(selectorName: "dismissSystemModalTouchBar:", touchBar: touchBar)
                || invokeTouchBarDismiss(selectorName: "dismissSystemModalFunctionBar:", touchBar: touchBar)
        }

        NSApp.touchBar = nil
        isSystemModalPresented = false
    }

    private func setControlStripPresence(_ visible: Bool) {
        guard let symbol = dlsym(dfrHandle, "DFRElementSetControlStripPresenceForIdentifier") else {
            return
        }

        typealias Function = @convention(c) (NSString, Bool) -> Void
        let function = unsafeBitCast(symbol, to: Function.self)
        function(Self.trayIdentifier.rawValue as NSString, visible)
    }

    private func setCloseBoxShownWhenFrontMost(_ shown: Bool) {
        guard let symbol = dlsym(dfrHandle, "DFRSystemModalShowsCloseBoxWhenFrontMost") else {
            return
        }

        typealias Function = @convention(c) (Bool) -> Void
        let function = unsafeBitCast(symbol, to: Function.self)
        function(shown)
    }

    private func invokeTouchBarClassMethod(selectorName: String, touchBar: NSTouchBar) -> Bool {
        let selector = NSSelectorFromString(selectorName)
        guard let metaclass: AnyClass = object_getClass(NSTouchBar.self),
              let method = class_getClassMethod(metaclass, selector) else {
            return false
        }

        typealias Function = @convention(c) (AnyClass, Selector, NSTouchBar, NSString) -> Void
        let function = unsafeBitCast(method_getImplementation(method), to: Function.self)
        function(NSTouchBar.self, selector, touchBar, Self.trayIdentifier.rawValue as NSString)
        return true
    }

    private func invokeTouchBarDismiss(selectorName: String, touchBar: NSTouchBar) -> Bool {
        let selector = NSSelectorFromString(selectorName)
        guard let metaclass: AnyClass = object_getClass(NSTouchBar.self),
              let method = class_getClassMethod(metaclass, selector) else {
            return false
        }

        typealias Function = @convention(c) (AnyClass, Selector, NSTouchBar) -> Void
        let function = unsafeBitCast(method_getImplementation(method), to: Function.self)
        function(NSTouchBar.self, selector, touchBar)
        return true
    }

    private func invokeClassMethod(on cls: AnyClass, selector: Selector, argument: AnyObject) {
        guard let metaclass: AnyClass = object_getClass(cls),
              let method = class_getClassMethod(metaclass, selector) else {
            return
        }

        typealias Function = @convention(c) (AnyClass, Selector, AnyObject) -> Void
        let function = unsafeBitCast(method_getImplementation(method), to: Function.self)
        function(cls, selector, argument)
    }
}
