import AppKit
import SwiftUI

@MainActor
final class OnboardingWindowController {
    private let settings: SettingsStore
    private var window: NSWindow?

    init(settings: SettingsStore) {
        self.settings = settings
    }

    /// At launch: whenever Accessibility is missing, or until onboarding was completed once.
    var shouldShowAtLaunch: Bool {
        !Permissions.hasAccessibility || !settings.hasCompletedOnboarding
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        Foreground.show(window, name: "Setup")
    }

    private func makeWindow() -> NSWindow {
        let view = OnboardingView { [weak self] in
            guard let self else { return }
            if Permissions.hasAccessibility { settings.hasCompletedOnboarding = true }
            window?.close()
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Pausa"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
