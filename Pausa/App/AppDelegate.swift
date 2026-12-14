import AppKit
import KeyboardShortcuts
@preconcurrency import ScreenCaptureKit

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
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
        hasHistory: { [weak self] in await self?.tracker.hasHistory() ?? false },
        deleteHistory: { [weak self] in await self?.deleteAllHistory() }
    )
    private lazy var onboarding = OnboardingWindowController(settings: settings)
    private let registry = WindowRegistry()
    private lazy var tracker = ActivityTracker(registry: registry, store: FocusLogStore())
    private lazy var catalog = WindowCatalog(registry: registry)
    private let thumbnails = ThumbnailService()
    private var detailsTask: Task<Void, Never>?
    /// Windows behind the cards currently on screen.
    private var shownWindows: [UUID: CatalogWindow] = [:]
    /// Windows hidden from their card, listed in the view's header while it's open.
    private var hiddenWindows: [UUID: CatalogWindow] = [:]
    /// Hidden while the view is open. Their history goes when it closes, so showing one again right away loses nothing.
    private var newlyHidden: Set<UUID> = []
    /// What ScreenCaptureKit listed when the view opened, to capture a window shown again.
    private var screenCaptureContent: SCShareableContent?
    private var workspaceTokens: [NSObjectProtocol] = []
    private var retentionTimer: Timer?

    private static let overlaySuspension = "overlay"

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppEnvironment.isRunningTests else {
            AppEnvironment.quietTestHost()
            return
        }
        AX.limitWaitingForHungApps()

        let isExcluded: (String?) -> Bool = { [settings] bundleID in
            settings.exclusions.isExcluded(bundleID: bundleID)
        }
        tracker.shouldIgnore = isExcluded
        catalog.shouldIgnore = isExcluded
        settings.onExcluded = { [weak self] bundleID in
            guard let self else { return }
            // The cache isn't indexed by app; the next view recaptures what it may still show.
            thumbnails.removeAll()
            Task { await self.tracker.forgetHistory(bundleID: bundleID) }
        }

        tracker.start()
        applyHistoryRetention()
        settings.onHistoryRetentionChange = { [weak self] _ in self?.applyHistoryRetention() }
        let retentionTimer = Timer(timeInterval: 60 * 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyHistoryRetention() }
        }
        retentionTimer.tolerance = 5 * 60
        RunLoop.main.add(retentionTimer, forMode: .common)
        self.retentionTimer = retentionTimer
        observeDesktopChanges()
        overlay.onDismiss = { [weak self] in
            guard let self else { return }
            detailsTask?.cancel()
            detailsTask = nil
            shownWindows = [:]
            hiddenWindows = [:]
            screenCaptureContent = nil
            let forgotten = newlyHidden
            newlyHidden = []
            Task { for id in forgotten { await self.tracker.forgetHistory(windowID: id) } }
            tracker.resume(Self.overlaySuspension)
        }

        NSApp.mainMenu = MainMenu.make()
        statusItem = StatusItemController(actions: .init(
            pause: { [weak self] in
                Log.hotkey.notice("menu bar icon clicked")
                self?.togglePause()
            },
            settings: { [weak self] in self?.showSettings() },
            permissions: { [weak self] in self?.onboarding.show() }
        ))
        ShortcutMigration.run()
        KeyboardShortcuts.onKeyDown(for: .togglePause) { [weak self] in
            Log.hotkey.notice("shortcut pressed")
            self?.togglePause()
        }
        Log.hotkey.notice("shortcut is \(KeyboardShortcuts.getShortcut(for: .togglePause)?.description ?? "none", privacy: .public)")
        observeShortcutField()

        if let setup = SetupWindow.atLaunch(hasAccessibility: Permissions.hasAccessibility, hasCompletedSetup: settings.hasCompletedOnboarding) {
            show(setup, reason: "launched")
        }
    }

    /// Pausa opened again while it runs (Finder, Spotlight, `open`). It has no window of its own, so it shows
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

    /// Sets Pausa up: the welcome window until setup is finished, then Settings on the Privacy pane.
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

    func togglePause() {
        if overlay.isVisible {
            overlay.dismiss(restoreFocus: true, reason: "toggled")
            return
        }
        // Without Accessibility the view would be empty: set Pausa up instead.
        if let setup = SetupWindow.whenInvoked(hasAccessibility: Permissions.hasAccessibility, hasCompletedSetup: settings.hasCompletedOnboarding) {
            show(setup, reason: "invoked without Accessibility")
            return
        }

        let now = Date.now
        // Catch a change of window the 2 s poll hasn't seen yet, then stop counting:
        // time spent looking at the view isn't focus on any window.
        tracker.refresh(now: now)
        tracker.suspend(Self.overlaySuspension)
        let windowsInFocus = tracker.windowsInFocus
        Log.overlay.notice("windows in focus: \(windowsInFocus.count, privacy: .public)")
        let snapshot = catalog.snapshot()
        thumbnails.retainOnly(registry.knownIDs.subtracting(registry.hiddenIDs))
        if !settings.showThumbnails { thumbnails.removeAll() }
        let focus = tracker.focusSummary(now: now)

        shownWindows = Dictionary(uniqueKeysWithValues: snapshot.windows.map { ($0.id, $0) })
        hiddenWindows = Dictionary(uniqueKeysWithValues: snapshot.hidden.map { ($0.id, $0) })
        let notice: OverlayModel.Notice? = settings.showThumbnails && !thumbnails.hasPermission ? .thumbnailsOff : nil
        let model = OverlayModel(
            cards: snapshot.windows.map { WindowCard(window: $0, focus: focus[$0.id]) },
            thumbnails: cachedThumbnails(for: snapshot.windows),
            notice: notice,
            hiddenCards: snapshot.hidden.map { WindowCard(window: $0, focus: nil) },
            order: settings.windowOrder,
            inFocusFirst: settings.inFocusFirst,
            windowsInFocus: windowsInFocus
        )
        model.onOrderChange = { [settings] order, inFocusFirst in
            settings.windowOrder = order
            settings.inFocusFirst = inFocusFirst
        }

        overlay.show(OverlayView(
            model: model,
            shortcut: KeyboardShortcuts.getShortcut(for: .togglePause)?.description,
            onSelect: { [weak self] id in self?.returnTo(id) },
            onHide: { [weak self] id in self?.hideWindow(id, in: model) },
            onExcludeApp: { [weak self] id in self?.excludeApp(ofWindow: id, in: model) },
            onShowHidden: { [weak self] id in self?.showHiddenWindow(id, in: model) },
            onShowAllHidden: { [weak self] in self?.showAllHiddenWindows(in: model) },
            onDismiss: { [weak self] in self?.overlay.dismiss(restoreFocus: true, reason: "clicked empty space") },
            onOpenSettings: { [weak self] in
                self?.overlay.dismiss(restoreFocus: false, reason: "open settings")
                self?.showSettings()
            },
            onOpenSetup: { [weak self] in
                self?.overlay.dismiss(restoreFocus: false, reason: "open setup")
                self?.onboarding.show()
            }
        ))

        detailsTask?.cancel()
        detailsTask = Task { [weak self] in
            await self?.loadScreenCaptureDetails(snapshot: snapshot, into: model)
        }
    }

    /// Second pass, once ScreenCaptureKit answers: windows on desktops not visited since launch,
    /// then thumbnails as they arrive.
    private func loadScreenCaptureDetails(snapshot: CatalogSnapshot, into model: OverlayModel) async {
        guard let content = await thumbnails.shareableContent(), !Task.isCancelled else { return }
        screenCaptureContent = content

        let resolved = ThumbnailService.resolve(
            snapshot.windows.map(\.matcherWindow), hidden: snapshot.hidden.map(\.matcherWindow),
            hiddenWindowIDs: registry.hiddenScreenCaptureWindows, in: content
        )
        let screenCaptureOnly = catalog.screenCaptureOnlyWindows(in: content, claimed: resolved.claimed)
        for window in screenCaptureOnly.hidden {
            hiddenWindows[window.id] = window
            model.hiddenCards.append(WindowCard(window: window, focus: nil))
        }
        let extras = screenCaptureOnly.shown
        if !extras.isEmpty {
            for window in extras { shownWindows[window.id] = window }
            model.addCards(extras.map { WindowCard(window: $0, focus: nil) })
            model.thumbnails.merge(cachedThumbnails(for: extras)) { current, _ in current }
        }

        guard settings.showThumbnails, !Task.isCancelled else { return }
        var targets = resolved.targets
        let byWindowID = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
        for window in extras {
            if let id = window.screenCaptureWindowID, let scWindow = byWindowID[id] { targets[window.id] = scWindow }
        }
        await thumbnails.capture(targets) { [weak self] id, image in
            // A card hidden or excluded while its thumbnail was on the way stays gone.
            guard self?.shownWindows[id] != nil else { return }
            model.thumbnails[id] = image
        }
    }

    private func cachedThumbnails(for windows: [CatalogWindow]) -> [UUID: CGImage] {
        guard settings.showThumbnails else { return [:] }
        return Dictionary(uniqueKeysWithValues: windows.compactMap { w in thumbnails.cachedImage(for: w.id).map { (w.id, $0) } })
    }

    private func returnTo(_ id: UUID) {
        guard let window = shownWindows[id] else {
            overlay.dismiss(restoreFocus: true, reason: "card for a closed window")
            return
        }
        overlay.dismiss(restoreFocus: false, reason: "card clicked")
        WindowActivator.bringToFront(window)
    }

    /// The card's window leaves the view and stays out until it closes or you show it again from the header:
    /// Pausa stops recording it and, once the view closes, forgets its focus time. Pausa doesn't recognize private
    /// browser windows, so this is how you keep one out.
    private func hideWindow(_ id: UUID, in model: OverlayModel) {
        guard let window = shownWindows.removeValue(forKey: id) else { return }
        if window.element == nil, let windowID = window.screenCaptureWindowID {
            registry.hide(screenCaptureWindow: windowID)
        } else {
            registry.hide(id)
        }
        hiddenWindows[id] = window
        newlyHidden.insert(id)
        model.hideCard(id)
        thumbnails.remove(id)
        Log.overlay.notice("window hidden from its card")
    }

    /// Same as excluding the app in Settings: it's never recorded, captured or shown again, and its history goes.
    private func excludeApp(ofWindow id: UUID, in model: OverlayModel) {
        guard let bundleID = shownWindows[id]?.bundleID, !bundleID.isEmpty else { return }
        settings.exclude(bundleID)
        for removed in model.removeCards(ofApp: bundleID) {
            shownWindows[removed] = nil
            hiddenWindows[removed] = nil
        }
        Log.overlay.notice("app excluded from its card")
    }

    /// Puts a hidden window's card back; Pausa records it again from now on.
    private func showHiddenWindow(_ id: UUID, in model: OverlayModel) {
        guard let window = hiddenWindows.removeValue(forKey: id) else { return }
        if window.element == nil, let windowID = window.screenCaptureWindowID {
            registry.unhide(screenCaptureWindow: windowID)
        } else {
            registry.unhide(id)
        }
        newlyHidden.remove(id)
        shownWindows[id] = window
        model.showHiddenCard(id)
        captureThumbnail(of: window, into: model)
        Log.overlay.notice("hidden window shown again")
    }

    private func showAllHiddenWindows(in model: OverlayModel) {
        for id in model.hiddenCards.map(\.id) { showHiddenWindow(id, in: model) }
    }

    /// A card shown again has no thumbnail yet: capture it, as the others were when the view opened.
    private func captureThumbnail(of window: CatalogWindow, into model: OverlayModel) {
        guard settings.showThumbnails, let content = screenCaptureContent else { return }
        let target: SCWindow?
        if window.element == nil {
            target = content.windows.first { $0.windowID == window.screenCaptureWindowID }
        } else {
            target = ThumbnailService.resolve(
                shownWindows.values.filter { $0.element != nil }.map(\.matcherWindow),
                hidden: hiddenWindows.values.filter { $0.element != nil }.map(\.matcherWindow),
                hiddenWindowIDs: registry.hiddenScreenCaptureWindows, in: content
            ).targets[window.id]
        }
        guard let target else { return }
        Task { [weak self] in
            await self?.thumbnails.capture([window.id: target]) { id, image in
                guard self?.shownWindows[id] != nil else { return }
                model.thumbnails[id] = image
            }
        }
    }

    /// AX only sees the current desktop, so Pausa remembers windows as you move between desktops
    /// and apps; they keep showing (and stay clickable) from anywhere.
    private func observeDesktopChanges() {
        let center = NSWorkspace.shared.notificationCenter
        workspaceTokens.append(center.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.catalog.learnVisibleWindows() }
        })
        workspaceTokens.append(center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let pid = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            MainActor.assumeIsolated {
                if let pid { self?.catalog.learnVisibleWindows(pid: pid) }
            }
        })
        catalog.learnVisibleWindows()
    }

    /// Diagnostics for changing the shortcut. Logs only the shortcut Pausa stores, never other keys.
    private func observeShortcutField() {
        let center = NotificationCenter.default
        center.addObserver(forName: ShortcutModel.shortcutDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let shortcut = KeyboardShortcuts.getShortcut(for: .togglePause)
                Log.hotkey.notice("shortcut set to \(shortcut.map { ShortcutText.spelledOut($0) } ?? "none", privacy: .public)")
            }
        }
    }

    // MARK: - Menu actions

    func showSettings() {
        settingsWindow.show()
    }

    private func deleteAllHistory() async {
        thumbnails.removeAll()
        await tracker.deleteAllHistory()
    }

    /// Removes the history older than the retention period. Runs at launch, when the period changes and hourly.
    private func applyHistoryRetention() {
        guard let cutoff = settings.historyRetention.cutoff(now: .now) else { return }
        Task { await tracker.forgetHistory(endedBefore: cutoff) }
    }
}

enum AppEnvironment {
    /// Tests run inside Pausa. They must never take the user's focus or put windows on their screen:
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
