import AppKit
@testable import Amainar

/// Windows for UI tests that never disturb the desktop: real, ordered in and drawable, but invisible,
/// click-through, and shown without activating Amainar.
@MainActor
enum TestWindows {
    static func make(_ rect: NSRect = .init(x: 200, y: 200, width: 520, height: 400)) -> NSWindow {
        let window = NSWindow(contentRect: rect, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        Foreground.showUnobtrusively(window)
        return window
    }

    /// For an alert about to be shown as a sheet.
    static func hide(_ alert: NSAlert) {
        alert.window.alphaValue = 0
        alert.window.hasShadow = false
        alert.window.ignoresMouseEvents = true
    }
}
