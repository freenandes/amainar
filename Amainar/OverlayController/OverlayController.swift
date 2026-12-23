import AppKit
import SwiftUI

/// Borderless full-screen panel that hosts the bird's-eye view.
/// On all Spaces, above normal and full-screen windows. ESC closes it.
///
/// It's a non-activating panel (like Spotlight): it takes keyboard focus without activating Amainar,
/// so ESC and the first click work immediately and the app you were in stays the active one.
@MainActor
final class OverlayController {
    private var panel: OverlayPanel?
    private var keyMonitor: Any?
    private var resignKeyObserver: NSObjectProtocol?
    private var previousApp: NSRunningApplication?
    private var shownAt: Date = .distantPast
    /// Right after opening, another window may briefly take focus back; don't treat that as "switched away".
    private static let resignKeyGrace: TimeInterval = 0.6
    /// The system's quick dissolve: in, then out a little faster, so closing never feels in the way.
    /// Core Animation runs it on the view's layer, so it starts with the view's first frame, however long that takes
    /// to draw; a fade of the window's alpha could finish before the first open after a while had drawn anything.
    private static let fadeIn: TimeInterval = 0.2
    private static let fadeOut: TimeInterval = 0.15
    /// Set while the view fades out; opening it again meanwhile cancels the close.
    private var closing: UUID?

    /// Called after the view closes, however it was closed.
    var onDismiss: (() -> Void)?

    var isVisible: Bool { panel?.isVisible == true && closing == nil }

    func show(_ rootView: some View) {
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front

        let screen = NSScreen.withMouse
        let panel = self.panel ?? OverlayPanel(frame: screen.frame)
        self.panel = panel
        panel.setFrame(screen.frame, display: false)
        let content = makeContentView(rootView: rootView)
        content.alphaValue = 0
        panel.contentView = content
        panel.onCancel = { [weak self] in self?.dismiss(restoreFocus: true, reason: "esc (cancelOperation)") }

        shownAt = .now
        closing = nil
        panel.ignoresMouseEvents = false
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeIn
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            content.animator().alphaValue = 1
        }
        installMonitors(for: panel)
        Log.overlay.notice("view shown; panel is key: \(panel.isKeyWindow, privacy: .public), Amainar active: \(NSApp.isActive, privacy: .public)")
    }

    /// Fades the view out; the app or window you go to comes forward right away, under it.
    /// - Parameter restoreFocus: give focus back to the app that was in front before the view opened.
    func dismiss(restoreFocus: Bool, reason: String = "") {
        guard let panel, isVisible else { return }
        Log.overlay.notice("view closed: \(reason, privacy: .public)")
        removeMonitors()
        let token = UUID()
        closing = token
        panel.ignoresMouseEvents = true
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeOut
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.contentView?.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.closing == token, let panel = self.panel else { return }
                self.closing = nil
                panel.orderOut(nil)
                panel.contentView = nil
            }
        }
        if restoreFocus, let previousApp, !previousApp.isTerminated, !previousApp.isActive {
            previousApp.activate(from: .current, options: [])
        }
        previousApp = nil
        onDismiss?()
    }

    private func makeContentView(rootView: some View) -> NSView {
        let hosting = FirstMouseHostingView(rootView: rootView.frame(maxWidth: .infinity, maxHeight: .infinity))
        hosting.appearance = NSAppearance(named: .darkAqua)
        return hosting
    }

    private func installMonitors(for panel: NSPanel) {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Escape, unless you're writing a note: then it only ends that.
            guard event.keyCode == 53, !(self?.panel?.firstResponder is NSText) else { return event }
            self?.dismiss(restoreFocus: true, reason: "esc")
            return nil
        }
        // Switching away (⌘Tab, clicking another app) closes the view.
        resignKeyObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.panelResignedKey() }
        }
    }

    private func panelResignedKey() {
        guard let panel, panel.isVisible else { return }
        if Date.now.timeIntervalSince(shownAt) < Self.resignKeyGrace {
            Log.overlay.notice("panel lost focus right after opening; taking it back")
            panel.makeKeyAndOrderFront(nil)
            return
        }
        dismiss(restoreFocus: false, reason: "switched to another app")
    }

    private func removeMonitors() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
        if let resignKeyObserver { NotificationCenter.default.removeObserver(resignKeyObserver) }
        resignKeyObserver = nil
    }
}

final class OverlayPanel: NSPanel {
    var onCancel: (() -> Void)?

    init(frame: NSRect) {
        // .nonactivatingPanel must be set at creation to take effect.
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// ESC when the hosting view doesn't handle it.
    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

/// Delivers the first click to SwiftUI even if the panel wasn't key yet.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

extension NSScreen {
    /// The screen under the pointer, falling back to the main screen.
    static var withMouse: NSScreen {
        let location = NSEvent.mouseLocation
        return screens.first { NSMouseInRect(location, $0.frame, false) } ?? main ?? screens[0]
    }
}
