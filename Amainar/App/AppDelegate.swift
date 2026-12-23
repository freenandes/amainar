import AppKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    // The entry point: only the runtime calls it, through `@main`.
    // swiftlint:disable:next unused_declaration
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    private var statusItem: StatusItemController?
    private let overlay = OverlayController()
    private let settings = SettingsStore()
    private lazy var settingsWindow = SettingsWindowController(
        settings: settings,
        hasHistory: { [weak self] in await self?.tracker.history.hasEntries() ?? false },
        deleteHistory: { [weak self] in await self?.deleteAllHistory() }
    )
    private lazy var onboarding = OnboardingWindowController(settings: settings)
    private let registry = WindowRegistry()
    private lazy var tracker = ActivityTracker(registry: registry, history: FocusHistory(store: FocusLogStore()))
    private lazy var catalog = WindowCatalog(registry: registry)
    private let thumbnails = Thumbnails()
    private lazy var notes = NoteStore()
    /// The bird's-eye view while it's open.
    private var session: OverlaySession?

    private static let overlaySuspension = "overlay"

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppEnvironment.isRunningTests else {
            AppEnvironment.quietTestHost()
            return
        }
        AX.limitWaitingForHungApps()

        let isExcluded: (String?) -> Bool = { [settings] in settings.exclusions.isExcluded(bundleID: $0) }
        tracker.shouldIgnore = isExcluded
        catalog.shouldIgnore = isExcluded
        let privateWindows = PrivateWindows(registry: registry) { [settings] in settings.excludesPrivateWindows }
        tracker.privateWindows = privateWindows
        catalog.privateWindows = privateWindows
        settings.onExcluded = { [weak self] bundleID in
            guard let self else { return }
            // The cache isn't indexed by app; the next view recaptures what it may still show.
            thumbnails.removeAll()
            notes.forget(bundleID: bundleID)
            Task { await self.tracker.history.forget(bundleID: bundleID) }
        }

        tracker.start()
        Task { await tracker.history.removeOldFields() }
        startHistoryRetention()
        UpdateCheck.shared.start()
        catalog.startLearningWindows()
        overlay.onDismiss = { [weak self] in
            self?.session?.end()
            self?.session = nil
            self?.tracker.resume(Self.overlaySuspension)
        }
        tracker.onSuspensionsChange = { [overlay] in overlay.isAway = !$0.subtracting([Self.overlaySuspension]).isEmpty }

        NSApp.mainMenu = MainMenu.make()
        statusItem = StatusItemController(actions: .init(
            pause: { [weak self] in self?.togglePause(because: "menu bar icon clicked") },
            settings: { [weak self] in self?.settingsWindow.show() }
        ))
        PermissionStatus.shared.watchAccessibility()
        ShortcutMigration.run()
        GlobalShortcut.start { [weak self] in self?.togglePause(because: "shortcut pressed") }
        ShortcutLog.start()

        if let setup = SetupWindow.atLaunch(hasAccessibility: Permissions.hasAccessibility, hasCompletedSetup: settings.hasCompletedOnboarding) {
            show(setup, reason: "launched")
        }
    }

    /// Amainar opened again while it runs (Finder, Spotlight, `open`). It has no window of its own, so it shows
    /// one only when Accessibility is missing.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !AppEnvironment.isRunningTests else { return false }
        if let setup = SetupWindow.whenInvoked(hasAccessibility: Permissions.hasAccessibility, hasCompletedSetup: settings.hasCompletedOnboarding) {
            show(setup, reason: "reopened without Accessibility")
        } else {
            Log.app.notice("reopened with Accessibility: nothing to show")
        }
        return false
    }

    /// Quitting or logging out with the view open keeps the note you were writing.
    func applicationWillTerminate(_ notification: Notification) {
        guard let session else { return }
        session.end()
        notes.queue.sync {}
    }

    /// Sets Amainar up: the welcome window until setup is finished, then Settings on the Privacy pane.
    private func show(_ setup: SetupWindow, reason: String) {
        switch setup {
        case .welcome:
            Log.app.notice("\(reason, privacy: .public): showing the welcome window")
            onboarding.show()
        case .privacySettings:
            Log.app.notice("\(reason, privacy: .public): showing Settings › Privacy")
            settingsWindow.show(pane: .privacy)
        }
    }

    // MARK: - Bird's-eye view

    private func togglePause(because reason: String) {
        Log.hotkey.notice("\(reason, privacy: .public)")
        if overlay.isVisible {
            overlay.dismiss(restoreFocus: true, reason: "toggled")
            return
        }
        // Without Accessibility the view would be empty: set Amainar up instead.
        if let setup = SetupWindow.whenInvoked(hasAccessibility: Permissions.hasAccessibility, hasCompletedSetup: settings.hasCompletedOnboarding) {
            show(setup, reason: "invoked without Accessibility")
            return
        }

        // Catch a change of window the 2 s poll hasn't seen yet, then stop counting:
        // time spent looking at the view isn't focus on any window.
        tracker.refresh()
        tracker.suspend(Self.overlaySuspension)
        let session = OverlaySession(tracker: tracker, catalog: catalog, thumbnails: thumbnails, settings: settings, notes: notes)
        self.session = session
        overlay.show(OverlayView(
            model: session.model,
            shortcut: GlobalShortcut.current()?.description,
            onSelect: { [weak self] id in self?.returnTo(id) },
            onHide: { [weak session] id in session?.hideWindow(id) },
            onExcludeApp: { [weak session] id in session?.excludeApp(ofWindow: id) },
            onShowHidden: { [weak session] id in session?.showHiddenWindow(id) },
            onDismiss: { [weak self] in self?.overlay.dismiss(restoreFocus: true, reason: "clicked empty space") },
            onOpenSettings: { [weak self] in
                self?.overlay.dismiss(restoreFocus: false, reason: "open settings")
                self?.settingsWindow.show()
            },
            onOpenSetup: { [weak self] in
                self?.overlay.dismiss(restoreFocus: false, reason: "open setup")
                self?.onboarding.show()
            },
            onOpenSystemSettings: { [weak self] pane in
                self?.overlay.dismiss(restoreFocus: false, reason: "open System Settings")
                Permissions.requestOrOpen(pane)
            }
        ))
    }

    private func returnTo(_ id: UUID) {
        guard let window = session?.shownWindow(id) else {
            overlay.dismiss(restoreFocus: true, reason: "card for a closed window")
            return
        }
        overlay.dismiss(restoreFocus: false, reason: "card clicked")
        WindowActivator.bringToFront(window)
    }

    // MARK: - Menu actions

    private func deleteAllHistory() async {
        thumbnails.removeAll()
        await tracker.deleteAllHistory()
    }

    // MARK: - History retention

    /// Removes the history older than the retention period: now, when the period changes and hourly.
    private func startHistoryRetention() {
        applyHistoryRetention()
        settings.onHistoryRetentionChange = { [weak self] _ in self?.applyHistoryRetention() }
        let retentionTimer = Timer(timeInterval: 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyHistoryRetention() }
        }
        retentionTimer.tolerance = 5 * 60
        RunLoop.main.add(retentionTimer, forMode: .common)
    }

    private func applyHistoryRetention() {
        guard let cutoff = settings.historyRetention.cutoff(now: .now) else { return }
        Task { await tracker.history.forget(endedBefore: cutoff) }
    }
}

enum AppEnvironment {
    /// Tests run inside Amainar. They must never take the user's focus or put windows on their screen:
    /// the test host can't become the active app, and its windows are shown fully transparent (`Foreground`).
    @MainActor
    static func quietTestHost() {
        NSApp.setActivationPolicy(.prohibited)
    }

    static var isRunningTests: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["XCTestConfigurationFilePath"] != nil
            || env["XCTestBundlePath"] != nil
            || env["XCTestSessionIdentifier"] != nil
    }
}
