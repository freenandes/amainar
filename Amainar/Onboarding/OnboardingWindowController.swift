import AppKit
import SwiftUI

/// The welcome window. Shown at launch until setup is finished, when Amainar is invoked or opened again without
/// Accessibility before then (after, that opens Settings › Privacy: `SetupWindow`), and from the menu's Permissions… item.
@MainActor
final class OnboardingWindowController {
    private let settings: SettingsStore
    private var window: NSWindow?
    private var closeObserver: NSObjectProtocol?

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        if !window.isVisible { window.center() }
        Foreground.show(window, name: "Setup")
        LiveRefresh.shared.windowShown(window)
    }

    private func makeWindow() -> NSWindow {
        let view = OnboardingView { [weak self] in
            self?.window?.close()
        }
        let hosting = NSHostingController(rootView: view)
        // The window takes the content's height and follows it.
        hosting.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: hosting)
        // The header already says "Welcome to Amainar": no title. No minimize or zoom.
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.title = Copy.Onboarding.title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.center()
        // Done and the close button both finish onboarding once Accessibility is allowed. Done is never
        // disabled: without Accessibility, invoking Amainar brings this window back.
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, Permissions.hasAccessibility else { return }
                self.settings.hasCompletedOnboarding = true
            }
        }
        return window
    }
}
