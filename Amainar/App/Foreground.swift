import AppKit

/// Brings Amainar's own windows and alerts in front of the app you were using.
///
/// Since macOS 14, `NSApp.activate()` is only a request, and macOS often declines it for a menu bar app
/// (its menu runs outside the app), which left Settings opening behind the frontmost app.
/// The window is ordered front regardless, so it's always visible; it takes keyboard focus as soon as
/// Amainar becomes active (at the latest when you click it).
@MainActor
enum Foreground {
    static func show(_ window: NSWindow, name: String) {
        if AppEnvironment.isRunningTests {
            showUnobtrusively(window)
            return
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak window] in
            guard let window, window.isVisible else { return }
            if !NSApp.isActive {
                // Asked again once the menu has closed; harmless if declined again.
                NSApp.activate()
                window.orderFrontRegardless()
            }
            Log.app.notice("\(name, privacy: .public) window shown; Amainar active: \(NSApp.isActive, privacy: .public), window key: \(window.isKeyWindow, privacy: .public)")
        }
    }

    @discardableResult
    static func runModal(_ alert: NSAlert) -> NSApplication.ModalResponse {
        if AppEnvironment.isRunningTests {
            alert.layout()
            showUnobtrusively(alert.window)
            return alert.runModal()
        }
        NSApp.activate()
        alert.layout()
        alert.window.orderFrontRegardless()
        return alert.runModal()
    }

    /// In tests: on screen as far as AppKit is concerned (laid out, sized, drawable), but invisible,
    /// click-through, and without activating Amainar, so the user's desktop is left alone.
    static func showUnobtrusively(_ window: NSWindow) {
        window.alphaValue = 0
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.orderFrontRegardless()
    }
}
