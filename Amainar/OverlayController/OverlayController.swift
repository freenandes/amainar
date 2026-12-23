import AppKit
import SwiftUI

/// Borderless full-screen panels that host the bird's-eye view, one on every display, so a pause leaves nothing else
/// in sight. On all Spaces, above normal and full-screen windows. ESC closes them.
///
/// They're non-activating panels (like Spotlight): they take keyboard focus without activating Amainar,
/// so ESC and the first click work immediately and the app you were in stays the active one.
@MainActor
final class OverlayController {
    /// While the view is open, one for each of `NSScreen.screens`, in the same order.
    private var panels: [OverlayPanel] = []
    private var previousApp: NSRunningApplication?
    private var tookKeyboardAt: Date = .distantPast
    /// Right after the view opens, or once you're back, another window may briefly take focus back; don't treat that
    /// as "switched away".
    private static let resignKeyGrace: TimeInterval = 0.6
    /// The system's quick dissolve: in, then out a little faster, so closing never feels in the way.
    private static let fadeIn: TimeInterval = 0.2
    private static let fadeOut: TimeInterval = 0.15
    /// Set while the view fades out; opening it again meanwhile cancels the close.
    private var closing: UUID?

    /// Called after the view closes, however it was closed.
    var onDismiss: (() -> Void)?
    /// The Mac is locked, asleep or on the screensaver. The view stays open for when you're back, and leaves the
    /// keyboard alone meanwhile: you may be typing your password.
    var isAway = false {
        didSet { if oldValue, !isAway, isVisible { takeKeyboard() } }
    }

    var isVisible: Bool { !panels.isEmpty && closing == nil }

    init() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Escape, unless you're writing a note: then it only ends that.
            guard let self, isVisible, event.keyCode == 53, !(event.window?.firstResponder is NSText) else { return event }
            dismiss(restoreFocus: true, reason: "esc")
            return nil
        }
        let center = NotificationCenter.default
        center.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
            // In a moment it's clear where the keyboard went: maybe to another display's panel, or the lock screen.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self?.panelResignedKey() }
        }
        center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.displaysChanged() }
        }
    }

    func show(_ view: OverlayView) {
        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
        closing = nil
        coverDisplays(with: view)
        takeKeyboard()
        Log.overlay.notice("view shown on \(self.panels.count, privacy: .public) displays; panel is key: \(self.panels.contains(where: \.isKeyWindow), privacy: .public), Amainar active: \(NSApp.isActive, privacy: .public)")
    }

    /// Fades the view out; the app or window you go to comes forward right away, under it.
    /// - Parameter restoreFocus: give focus back to the app that was in front before the view opened.
    func dismiss(restoreFocus: Bool, reason: String = "") {
        guard isVisible else { return }
        Log.overlay.notice("view closed: \(reason, privacy: .public)")
        let token = UUID()
        closing = token
        for panel in panels { panel.ignoresMouseEvents = true }
        fade(to: 0, over: Self.fadeOut, .easeIn) { [weak self] in
            guard let self, closing == token else { return }
            closing = nil
            for panel in panels { panel.close() }
            panels = []
        }
        if restoreFocus, let previousApp, !previousApp.isTerminated, !previousApp.isActive {
            previousApp.activate(from: .current, options: [])
        }
        previousApp = nil
        onDismiss?()
    }

    /// Puts the view on each display there is now. Where it already was, it stays as you left it.
    private func coverDisplays(with view: OverlayView) {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return } // for a moment, as displays wake up
        let old = panels
        panels = zip(screens, Display.all(screens.map(\.frame))).map { screen, display in
            let panel = old.first { $0.frame == screen.frame } ?? OverlayPanel(frame: screen.frame)
            panel.onCancel = { [weak self] in self?.dismiss(restoreFocus: true, reason: "esc (cancelOperation)") }
            panel.hosting.rootView = view
            panel.hosting.rootView?.display = display
            panel.ignoresMouseEvents = false
            panel.orderFrontRegardless()
            return panel
        }
        for panel in old where !panels.contains(panel) { panel.close() }
        fade(to: 1, over: Self.fadeIn, .easeOut)
    }

    /// Core Animation runs it on the view's layer, so it starts with the view's first frame, however long that takes
    /// to draw; a fade of the window's alpha could finish before the first open after a while had drawn anything.
    private func fade(to alpha: CGFloat, over duration: TimeInterval, _ curve: CAMediaTimingFunctionName, then done: @escaping @MainActor () -> Void = {}) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: curve)
            for panel in panels { panel.hosting.animator().alphaValue = alpha }
        } completionHandler: { MainActor.assumeIsolated(done) }
    }

    private func displaysChanged() {
        // Also sent when no display came, went or moved, like when its brightness changes.
        guard isVisible, NSScreen.screens.map(\.frame) != panels.map(\.frame), let view = panels[0].hosting.rootView else { return }
        coverDisplays(with: view)
        if !isAway { takeKeyboard() }
    }

    /// Gives the keyboard to the view on the display you're at, unless the view on another has it.
    private func takeKeyboard() {
        tookKeyboardAt = .now
        guard !panels.contains(where: \.isKeyWindow) else { return }
        let panel = panels.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? panels.first
        panel?.makeKeyAndOrderFront(nil)
    }

    /// Going to another app (⌘Tab, Spotlight) closes the view. An app that comes forward on its own doesn't: you may
    /// have stepped away.
    private func panelResignedKey() {
        guard isVisible, !isAway, !panels.contains(where: \.isKeyWindow),
              // As the Mac locks, no app is in front, then the lock screen is; `isAway` may follow a moment later.
              let front = NSWorkspace.shared.frontmostApplication, front.bundleIdentifier != "com.apple.loginwindow" else { return }
        if Date.now.timeIntervalSince(tookKeyboardAt) < Self.resignKeyGrace || IdleMonitor.secondsSinceLastInput() > 1 {
            Log.overlay.notice("view lost the keyboard; taking it back")
            takeKeyboard()
        } else {
            dismiss(restoreFocus: false, reason: "switched to another app")
        }
    }
}

final class OverlayPanel: NSPanel {
    var onCancel: (() -> Void)?
    fileprivate let hosting = FirstMouseHostingView<OverlayView?>(rootView: nil)

    init(frame: NSRect) {
        // .nonactivatingPanel must be set at creation to take effect.
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        hosting.sizingOptions = [] // the panel is as big as its display, whatever the view would like
        hosting.appearance = NSAppearance(named: .darkAqua)
        hosting.alphaValue = 0
        contentView = hosting
    }

    override var canBecomeKey: Bool { true }

    /// A right-click doesn't make a window key, so a note added from a card's menu would miss what you type while
    /// another display's panel has the keyboard.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .rightMouseDown { makeKey() }
        super.sendEvent(event)
    }

    /// ESC when the hosting view doesn't handle it.
    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }
}

/// Delivers the first click to SwiftUI even if the panel wasn't key yet.
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
