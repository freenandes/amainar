import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController {
    static let contentWidth: CGFloat = 520
    /// Below this the window stops shrinking (unless the screen itself is shorter); the content scrolls instead.
    static let minimumContentHeight: CGFloat = 260

    private let settings: SettingsStore
    /// Deletes for real; called only after the confirmation sheet.
    private let deleteHistory: () -> Void
    private(set) var window: NSWindow?
    private var observers: [NSObjectProtocol] = []

    init(settings: SettingsStore, deleteHistory: @escaping () -> Void) {
        self.settings = settings
        self.deleteHistory = deleteHistory
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        if !window.isVisible {
            // Open as tall as the content needs, but never taller than the screen.
            fit(window, preferredContentHeight: idealContentHeight())
            window.center()
        }
        Foreground.show(window, name: "Settings")
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(rootView: SettingsView(settings: settings) { [weak self] in
            self?.confirmDeleteHistory()
        })
        // Pausa sizes the window itself; otherwise it grows with its content, past the bottom of the screen.
        hosting.sizingOptions = []

        let window = NSWindow(contentViewController: hosting)
        window.title = "Pausa Settings"
        window.styleMask = [.titled, .closable, .resizable]
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: Self.contentWidth, height: Self.minimumContentHeight)
        window.contentMaxSize = NSSize(width: Self.contentWidth, height: .greatestFiniteMagnitude)
        window.setContentSize(NSSize(width: Self.contentWidth, height: Self.minimumContentHeight))

        // Moved to a smaller display, or the resolution changed: shrink to fit again.
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: NSWindow.didChangeScreenNotification, object: window, queue: .main) { [weak self, weak window] _ in
                MainActor.assumeIsolated {
                    guard let self, let window else { return }
                    self.fit(window, preferredContentHeight: nil)
                }
            },
            center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self, weak window] _ in
                MainActor.assumeIsolated {
                    guard let self, let window, window.isVisible else { return }
                    self.fit(window, preferredContentHeight: nil)
                }
            },
        ]
        return window
    }

    private func confirmDeleteHistory() {
        guard let window else { return }
        let alert = Confirmation.destructiveAlert(
            message: "Delete all history?",
            informative: "This removes every recorded focus period and cached thumbnail. It can't be undone.",
            action: "Delete"
        )
        Confirmation.present(alert, on: window) { [weak self] confirmed in
            if confirmed { self?.deleteHistory() }
        }
    }

    /// How tall the settings would be with no scrolling, measured on a throwaway copy of the view.
    private func idealContentHeight() -> CGFloat {
        let probe = NSHostingView(rootView: SettingsView(settings: settings, onDeleteHistory: {})
            .fixedSize(horizontal: false, vertical: true))
        return probe.fittingSize.height
    }

    /// Keeps the window inside its screen's usable area. `nil` keeps the current height if it still fits.
    private func fit(_ window: NSWindow, preferredContentHeight: CGFloat?) {
        guard let screen = window.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        let chrome = window.frame.height - window.contentRect(forFrameRect: window.frame).height
        let preferred = preferredContentHeight.map { $0 + chrome } ?? window.frame.height
        let frame = WindowFit.frame(
            for: window.frame,
            preferredHeight: preferred,
            minimumHeight: Self.minimumContentHeight + chrome,
            within: visible
        )
        // Dragging the bottom edge can't make it taller than the screen either.
        window.maxSize = NSSize(width: window.frame.width, height: visible.height)
        window.setFrame(frame, display: true)
    }
}
