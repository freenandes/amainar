import AppKit
import SwiftUI

@MainActor
final class OnboardingWindowController {
    private let settings: SettingsStore
    private var window: NSWindow?
    private var closeObserver: NSObjectProtocol?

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
            self?.window?.close()
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Pausa"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        // Done and the close button both finish setup once Accessibility is allowed; otherwise closing the
        // window with its close button would bring setup back at every launch.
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
