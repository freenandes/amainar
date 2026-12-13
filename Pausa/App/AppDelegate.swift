import AppKit
import KeyboardShortcuts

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
    private lazy var settingsWindow = SettingsWindowController(settings: settings) { [weak self] in
        self?.deleteAllHistory()
    }
    private lazy var onboarding = OnboardingWindowController(settings: settings)
    private let registry = WindowRegistry()
    private lazy var tracker = ActivityTracker(registry: registry, store: FocusLogStore())
    private lazy var catalog = WindowCatalog(registry: registry)
    private let thumbnails = ThumbnailService()
    private var detailsTask: Task<Void, Never>?
    /// Windows behind the cards currently on screen.
    private var shownWindows: [UUID: CatalogWindow] = [:]
    private var workspaceTokens: [NSObjectProtocol] = []

    private static let overlaySuspension = "overlay"

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppEnvironment.isRunningTests else { return }
        AX.limitWaitingForHungApps()

        let shouldIgnore: (String?, String?) -> Bool = { [settings] bundleID, title in
            settings.exclusions.shouldIgnore(bundleID: bundleID, windowTitle: title)
        }
        tracker.shouldIgnore = shouldIgnore
        catalog.shouldIgnore = shouldIgnore
        settings.onExcluded = { [weak self] bundleID in
            guard let self else { return }
            // The cache isn't indexed by app; the next view recaptures what it may still show.
            thumbnails.removeAll()
            Task { await self.tracker.forgetHistory(bundleID: bundleID) }
        }

        tracker.start()
        observeDesktopChanges()
        overlay.onDismiss = { [weak self] in
            guard let self else { return }
            detailsTask?.cancel()
            detailsTask = nil
            shownWindows = [:]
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

        if onboarding.shouldShowAtLaunch {
            onboarding.show()
        }
    }

    // MARK: - Bird's-eye view

    func togglePause() {
        if overlay.isVisible {
            overlay.dismiss(restoreFocus: true, reason: "toggled")
            return
        }

        let now = Date.now
        // Time spent looking at the view isn't focus on any window.
        tracker.suspend(Self.overlaySuspension)
        let snapshot = catalog.snapshot()
        thumbnails.retainOnly(registry.knownIDs)
        if !settings.showThumbnails { thumbnails.removeAll() }
        let focus = tracker.focusSummary(now: now)

        shownWindows = Dictionary(uniqueKeysWithValues: snapshot.windows.map { ($0.id, $0) })
        let notice: OverlayModel.Notice? =
            !AXIsProcessTrusted() ? .needsAccessibility
            : (settings.showThumbnails && !thumbnails.hasPermission ? .thumbnailsOff : nil)
        let model = OverlayModel(
            cards: Self.sorted(snapshot.windows.map { WindowCard(window: $0, focus: focus[$0.id]) }),
            thumbnails: cachedThumbnails(for: snapshot.windows),
            notice: notice,
            now: now
        )

        overlay.show(OverlayView(
            model: model,
            shortcut: KeyboardShortcuts.getShortcut(for: .togglePause)?.description,
            onSelect: { [weak self] id in self?.returnTo(id) },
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

        let resolved = ThumbnailService.resolve(snapshot.windows.map(\.matcherWindow), hidden: snapshot.hidden, in: content)
        let extras = catalog.screenCaptureOnlyWindows(in: content, claimed: resolved.claimed)
        if !extras.isEmpty {
            for window in extras { shownWindows[window.id] = window }
            model.cards = Self.sorted(model.cards + extras.map { WindowCard(window: $0, focus: nil) })
            model.thumbnails.merge(cachedThumbnails(for: extras)) { current, _ in current }
        }

        guard settings.showThumbnails, !Task.isCancelled else { return }
        var targets = resolved.targets
        let byWindowID = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
        for window in extras {
            if let id = window.screenCaptureWindowID, let scWindow = byWindowID[id] { targets[window.id] = scWindow }
        }
        await thumbnails.capture(targets) { id, image in model.thumbnails[id] = image }
    }

    private func cachedThumbnails(for windows: [CatalogWindow]) -> [UUID: CGImage] {
        guard settings.showThumbnails else { return [:] }
        return Dictionary(uniqueKeysWithValues: windows.compactMap { w in thumbnails.cachedImage(for: w.id).map { (w.id, $0) } })
    }

    private static func sorted(_ cards: [WindowCard]) -> [WindowCard] {
        FocusStats.sortedByRecency(
            cards,
            lastFocus: { $0.focus?.lastFocus },
            tieBreaker: { a, b in
                let byApp = a.appName.localizedStandardCompare(b.appName)
                return byApp == .orderedSame ? a.title.localizedStandardCompare(b.title) == .orderedAscending : byApp == .orderedAscending
            }
        )
    }

    private func returnTo(_ id: UUID) {
        guard let window = shownWindows[id] else {
            overlay.dismiss(restoreFocus: true, reason: "card for a closed window")
            return
        }
        overlay.dismiss(restoreFocus: false, reason: "card clicked")
        WindowActivator.bringToFront(window)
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
        center.addObserver(forName: ShortcutRecording.shortcutDidChange, object: nil, queue: .main) { _ in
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

    private func deleteAllHistory() {
        thumbnails.removeAll()
        Task { await tracker.deleteAllHistory() }
    }
}

enum AppEnvironment {
    static var isRunningTests: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["XCTestConfigurationFilePath"] != nil
            || env["XCTestBundlePath"] != nil
            || env["XCTestSessionIdentifier"] != nil
    }
}
